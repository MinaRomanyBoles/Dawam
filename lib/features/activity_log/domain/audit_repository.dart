import 'audit_event.dart';
import 'audit_filters.dart';

abstract class AuditRepository {
  Future<List<AuditEvent>> list({
    required String companyId,
    required AuditFilters filters,
    AuditEvent? before,
    int limit = 30,
  });
}
