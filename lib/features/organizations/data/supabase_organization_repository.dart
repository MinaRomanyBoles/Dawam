import '../../../core/network/app_failure.dart';
import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../../../core/time/assignment_dates.dart';
import '../../../core/time/cairo_time.dart';
import '../domain/org_models.dart';
import '../domain/organization_repository.dart';
import '../domain/radius_validator.dart';

class SupabaseOrganizationRepository implements OrganizationRepository {
  SupabaseOrganizationRepository(SupabaseGateway gateway, {RpcClient? rpc})
    : _gateway = gateway,
      _rpc = rpc ?? RpcClient(gateway);

  final SupabaseGateway _gateway;
  final RpcClient _rpc;

  Future<void> _ensureBranchRadiusSupported() async {
    try {
      await _rpc.probeColumn('branches', 'verification_radius_m');
    } on AppFailure catch (failure) {
      final lower = failure.message.toLowerCase();
      if (lower.contains('42703') ||
          lower.contains('does not exist') ||
          lower.contains('verification_radius_m') ||
          failure.code == '42703') {
        throw const AppFailure(
          FailureKind.config,
          'backend_upgrade_required',
          code: 'backend_upgrade_required',
        );
      }
      rethrow;
    }
  }

  int _requireConfirmedRadius(Map<String, dynamic> response, {int? expected}) {
    final confirmed = (response['verification_radius_m'] as num?)?.toInt();
    if (confirmed == null ||
        confirmed <= 0 ||
        (expected != null && confirmed != expected)) {
      throw const AppFailure(
        FailureKind.config,
        'backend_upgrade_required',
        code: 'backend_upgrade_required',
      );
    }
    return confirmed;
  }

  @override
  Future<List<CompanySummary>> listCompanies() async {
    final uid = _gateway.requireClient().auth.currentUser?.id;
    final companies = await _rpc.selectEq('companies', {'owner_id': ?uid});
    final branches = await _rpc.select('branches');
    return companies.where((row) => row['archived_at'] == null).map((row) {
      final id = row['id'].toString();
      final count = branches
          .where(
            (branch) =>
                branch['company_id'].toString() == id &&
                branch['archived_at'] == null,
          )
          .length;
      return CompanySummary(
        id: id,
        name: row['name']?.toString() ?? '',
        branchCount: count,
      );
    }).toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<CompanySummary> createCompany({
    required String name,
    String? firstBranch,
    int? firstBranchRadiusM,
    String? department,
  }) async {
    final hasFirstBranch = firstBranch != null && firstBranch.trim().isNotEmpty;
    final requestedRadius = firstBranchRadiusM ?? kDefaultVerificationRadiusM;
    if (hasFirstBranch) {
      // Fail closed BEFORE mutating data (do not create an orphan company on 030/031).
      await _ensureBranchRadiusSupported();
    }
    final created = _rpc.asMap(
      await _rpc.rpc('manage_organization', {
        'p_company_id': null,
        'p_level': 'company',
        'p_payload': {'name': name},
      }),
    );
    final companyId = created['id'].toString();
    var branchCount = 0;
    if (hasFirstBranch) {
      final branch = _rpc.asMap(
        await _rpc.rpc('manage_organization', {
          'p_company_id': companyId,
          'p_level': 'branch',
          'p_payload': {
            'name': firstBranch.trim(),
            'verification_radius_m': requestedRadius,
          },
        }),
      );
      _requireConfirmedRadius(branch, expected: requestedRadius);
      branchCount = 1;
      if (department != null && department.trim().isNotEmpty) {
        await _rpc.rpc('manage_organization', {
          'p_company_id': companyId,
          'p_level': 'department',
          'p_payload': {'name': department.trim(), 'branch_id': branch['id']},
        });
      }
    }
    return CompanySummary(id: companyId, name: name, branchCount: branchCount);
  }

  @override
  Future<List<DepartmentSummary>> listDepartments(String companyId) async {
    final departments = await _rpc.select('departments', companyId: companyId);
    return departments
        .where((row) => row['archived_at'] == null)
        .map(
          (row) => DepartmentSummary(
            id: row['id'].toString(),
            branchId: row['branch_id'].toString(),
            name: row['name']?.toString() ?? '',
          ),
        )
        .where((item) => item.name.isNotEmpty)
        .toList();
  }

  @override
  Future<List<BranchSummary>> listBranches(String companyId) async {
    final branches = await _rpc.select('branches', companyId: companyId);
    final departments = await _rpc.select('departments', companyId: companyId);
    final assignments = await _rpc.select('assignments', companyId: companyId);
    final today = CairoTime.cairoDateOnly(DateTime.now().toUtc());
    return branches.where((row) => row['archived_at'] == null).map((row) {
      final id = row['id'].toString();
      if (!row.containsKey('verification_radius_m') ||
          row['verification_radius_m'] == null) {
        throw const AppFailure(
          FailureKind.config,
          'backend_upgrade_required',
          code: 'backend_upgrade_required',
        );
      }
      final radius = (row['verification_radius_m'] as num).toInt();
      return BranchSummary(
        id: id,
        name: row['name']?.toString() ?? '',
        latitude: (row['latitude'] as num?)?.toDouble(),
        longitude: (row['longitude'] as num?)?.toDouble(),
        verificationRadiusM: radius,
        version: (row['version'] as num?)?.toInt() ?? 1,
        employeeCount: assignments
            .where(
              (item) =>
                  item['branch_id'].toString() == id &&
                  assignmentActiveOn(item['active_dates'], today),
            )
            .map((item) => item['employee_id'].toString())
            .toSet()
            .length,
        departments: departments
            .where(
              (item) =>
                  item['branch_id'].toString() == id &&
                  item['archived_at'] == null,
            )
            .map((item) => item['name']?.toString() ?? '')
            .where((name) => name.isNotEmpty)
            .toList(),
      );
    }).toList();
  }

  @override
  Future<BranchSummary> saveBranch({
    required String companyId,
    String? branchId,
    required String name,
    double? latitude,
    double? longitude,
    int? verificationRadiusM,
    int? expectedVersion,
    List<String> departments = const [],
  }) async {
    if (verificationRadiusM != null) {
      // Fail closed BEFORE mutating data on legacy 030/031 backends.
      await _ensureBranchRadiusSupported();
      // Never allow an existing-branch radius edit without an explicit version.
      if (branchId != null && expectedVersion == null) {
        throw const AppFailure(
          FailureKind.conflict,
          'version_required',
          code: 'version_required',
        );
      }
    }
    final payload = <String, dynamic>{
      'name': name,
      'id': ?branchId,
      'latitude': ?latitude,
      'longitude': ?longitude,
      'verification_radius_m': ?verificationRadiusM,
    };
    Map<String, dynamic> saved;
    try {
      saved = _rpc.asMap(
        await _rpc.rpc('manage_organization', {
          'p_company_id': companyId,
          'p_level': 'branch',
          'p_payload': payload,
          'p_expected_version': ?expectedVersion,
        }),
      );
    } on AppFailure catch (failure) {
      final lower = failure.message.toLowerCase();
      if (lower.contains('version_conflict') ||
          lower.contains('version_required')) {
        throw AppFailure(
          FailureKind.conflict,
          lower.contains('version_required')
              ? 'version_required'
              : 'version_conflict',
          code: lower.contains('version_required')
              ? 'version_required'
              : 'version_conflict',
        );
      }
      if (lower.contains('invalid_verification_radius')) {
        throw const AppFailure(
          FailureKind.validation,
          'invalid_verification_radius',
          code: 'invalid_verification_radius',
        );
      }
      if (lower.contains('location_required_without_coordinates')) {
        throw const AppFailure(
          FailureKind.validation,
          'location_required_without_coordinates',
          code: 'location_required_without_coordinates',
        );
      }
      rethrow;
    }
    final id = (saved['id'] ?? branchId).toString();
    // Require authoritative server confirmation — never substitute requested value.
    final savedRadius = _requireConfirmedRadius(
      saved,
      expected: verificationRadiusM,
    );
    final savedVersion = (saved['version'] as num?)?.toInt();
    if (savedVersion == null || savedVersion < 1) {
      throw const AppFailure(FailureKind.server, 'Unexpected server payload.');
    }
    final existing = await _rpc.select('departments', companyId: companyId);
    for (final dep in departments) {
      final trimmed = dep.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final already = existing.any(
        (row) =>
            row['branch_id'].toString() == id &&
            (row['name']?.toString().toLowerCase() == trimmed.toLowerCase()),
      );
      if (!already) {
        await _rpc.rpc('manage_organization', {
          'p_company_id': companyId,
          'p_level': 'department',
          'p_payload': {'name': trimmed, 'branch_id': id},
        });
      }
    }
    return BranchSummary(
      id: id,
      name: name,
      latitude: latitude,
      longitude: longitude,
      verificationRadiusM: savedRadius,
      version: savedVersion,
      departments: departments,
    );
  }
}
