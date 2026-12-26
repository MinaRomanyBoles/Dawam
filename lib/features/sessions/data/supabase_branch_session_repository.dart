import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/branch_session_repository.dart';
import '../domain/session_models.dart';

class SupabaseBranchSessionRepository implements BranchSessionRepository {
  SupabaseBranchSessionRepository(SupabaseGateway gateway)
    : _rpc = RpcClient(gateway);

  final RpcClient _rpc;
  final Map<String, String> _qrPayloads = {};

  @override
  Future<BranchSessionSnapshot> load(String companyId, String branchId) async {
    final branches = await _rpc.selectEq('branches', {
      'company_id': companyId,
      'id': branchId,
    });
    final sessions = await _rpc.selectEq('sessions', {
      'company_id': companyId,
      'branch_id': branchId,
    });
    sessions.sort(
      (a, b) => (b['created_at']?.toString() ?? '').compareTo(
        a['created_at']?.toString() ?? '',
      ),
    );
    final session = sessions.isEmpty ? null : sessions.first;
    Map<String, dynamic>? policy;
    if (session != null) {
      final policies = await _rpc.selectEq('policy_versions', {
        'company_id': companyId,
        'session_id': session['id'],
      });
      policies.sort(
        (a, b) => ((b['revision'] as num?) ?? 0).compareTo(
          (a['revision'] as num?) ?? 0,
        ),
      );
      if (policies.isNotEmpty) {
        policy = policies.first;
      }
    }
    final branch = branches.isEmpty ? <String, dynamic>{} : branches.first;
    Map<String, dynamic> current = const {};
    try {
      current = _rpc.asMap(
        await _rpc.rpc('current_qr', {
          'p_company_id': companyId,
          'p_branch_id': branchId,
        }),
      );
    } catch (_) {
      current = const {};
    }
    final stateName = session == null
        ? 'inactive'
        : session['state'] == 'stopped'
        ? 'paused'
        : session['state']?.toString() ?? 'inactive';
    final validity = session?['validity']?.toString() ?? '';
    return BranchSessionSnapshot(
      branchId: branchId,
      branchName: branch['name']?.toString() ?? '',
      state: BranchSessionState.values.firstWhere(
        (value) => value.name == stateName,
        orElse: () => BranchSessionState.inactive,
      ),
      continuous: session == null || validity.contains('infinity'),
      requiresQr: policy?['requires_qr'] == true,
      requiresLocation:
          policy?['requires_location'] == true ||
          branch['location_required'] == true,
      verificationRadiusM:
          (policy?['verification_radius_m'] as num?)?.toInt() ??
          (branch['verification_radius_m'] as num?)?.toInt() ??
          50,
      startedAt: DateTime.tryParse(
        session?['created_at']?.toString() ?? '',
      )?.toUtc(),
      qrPayload: _qrPayloads['$companyId:$branchId'],
      qrIssued: current['issued'] == true,
      qrIssuedAt: DateTime.tryParse(
        current['issued_at']?.toString() ?? '',
      )?.toUtc(),
    );
  }

  @override
  Future<BranchSessionSnapshot> control({
    required String companyId,
    required String branchId,
    required String action,
    bool? continuous,
    bool? requiresQr,
    bool? requiresLocation,
    DateTime? until,
  }) async {
    final mapped = action == 'pause' ? 'stop' : action;
    await _rpc.rpc('control_session', {
      'p_company_id': companyId,
      'p_branch_id': branchId,
      'p_action': mapped,
      'p_until': until?.toUtc().toIso8601String(),
      'p_requires_qr': requiresQr ?? false,
      'p_requires_location': requiresLocation ?? false,
    });
    return load(companyId, branchId);
  }

  @override
  Future<String> issueQr(String companyId, String branchId) {
    return _storeToken(companyId, branchId, 'issue_qr');
  }

  @override
  Future<String> rotateQr(String companyId, String branchId) {
    return _storeToken(companyId, branchId, 'rotate_qr');
  }

  Future<String> _storeToken(
    String companyId,
    String branchId,
    String rpcName,
  ) async {
    final data = await _rpc.rpc(rpcName, {
      'p_company_id': companyId,
      'p_branch_id': branchId,
    });
    final token = _rpc.asMap(data)['token']?.toString() ?? '';
    final payload = 'dawam://branch?token=$token';
    _qrPayloads['$companyId:$branchId'] = payload;
    return payload;
  }

  @override
  Future<String?> resolveBranchLink(Uri uri) async {
    if (uri.scheme != 'dawam' || uri.host != 'branch') {
      return null;
    }
    final token = uri.queryParameters['token'] ?? uri.pathSegments.join();
    if (token.isEmpty) {
      return null;
    }
    return token;
  }
}
