import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/audit_event.dart';
import '../domain/audit_filters.dart';
import '../domain/audit_repository.dart';

class SupabaseAuditRepository implements AuditRepository {
  SupabaseAuditRepository(SupabaseGateway gateway) : _rpc = RpcClient(gateway);

  final RpcClient _rpc;

  @override
  Future<List<AuditEvent>> list({
    required String companyId,
    required AuditFilters filters,
    AuditEvent? before,
    int limit = 30,
  }) async {
    final data = await _rpc.rpc('list_audit_events', {
      'p_company_id': companyId,
      'p_from': filters.from?.toUtc().toIso8601String(),
      'p_to': filters.to?.toUtc().toIso8601String(),
      'p_actor_id': filters.actorId.trim().isEmpty
          ? null
          : filters.actorId.trim(),
      'p_entity_type': filters.entityType,
      'p_action': filters.action,
      'p_entity_key': filters.entityKey.trim().isEmpty
          ? null
          : filters.entityKey.trim(),
      'p_search': filters.search.trim().isEmpty ? null : filters.search.trim(),
      'p_before_event_time': before?.eventTime.toUtc().toIso8601String(),
      'p_before_id': before?.id,
      'p_limit': limit.clamp(1, 100).toInt(),
    });
    return _rpc.asList(data).map(AuditEvent.fromMap).toList(growable: false);
  }
}
