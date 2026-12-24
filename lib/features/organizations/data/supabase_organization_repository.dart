import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/org_models.dart';
import '../domain/organization_repository.dart';

class SupabaseOrganizationRepository implements OrganizationRepository {
  SupabaseOrganizationRepository(SupabaseGateway gateway)
    : _gateway = gateway,
      _rpc = RpcClient(gateway);

  final SupabaseGateway _gateway;
  final RpcClient _rpc;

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
    String? department,
  }) async {
    final created = _rpc.asMap(
      await _rpc.rpc('manage_organization', {
        'p_company_id': null,
        'p_level': 'company',
        'p_payload': {'name': name},
      }),
    );
    final companyId = created['id'].toString();
    var branchCount = 0;
    if (firstBranch != null && firstBranch.trim().isNotEmpty) {
      final branch = _rpc.asMap(
        await _rpc.rpc('manage_organization', {
          'p_company_id': companyId,
          'p_level': 'branch',
          'p_payload': {'name': firstBranch.trim()},
        }),
      );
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
    return branches.where((row) => row['archived_at'] == null).map((row) {
      final id = row['id'].toString();
      return BranchSummary(
        id: id,
        name: row['name']?.toString() ?? '',
        latitude: (row['latitude'] as num?)?.toDouble(),
        longitude: (row['longitude'] as num?)?.toDouble(),
        employeeCount: assignments
            .where((item) => item['branch_id'].toString() == id)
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
    List<String> departments = const [],
  }) async {
    final payload = <String, dynamic>{
      'name': name,
      'id': ?branchId,
      'latitude': ?latitude,
      'longitude': ?longitude,
    };
    final saved = _rpc.asMap(
      await _rpc.rpc('manage_organization', {
        'p_company_id': companyId,
        'p_level': 'branch',
        'p_payload': payload,
      }),
    );
    final id = (saved['id'] ?? branchId).toString();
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
      departments: departments,
    );
  }
}
