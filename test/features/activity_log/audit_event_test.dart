import 'package:dawam/features/activity_log/domain/audit_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AuditEvent maps safe RPC fields and JSON values', () {
    final event = AuditEvent.fromMap({
      'id': 'event-1',
      'actor_id': 'manager-1',
      'actor_name': 'Manager A',
      'entity_type': 'employee',
      'entity_key': 'employee-1',
      'action': 'update',
      'reason': 'Profile correction',
      'old_values': {'name': 'Ahmed'},
      'new_values': {'name': 'Mohamed'},
      'event_time': '2026-12-30T10:00:00Z',
    });

    expect(event.actorName, 'Manager A');
    expect(event.oldValues['name'], 'Ahmed');
    expect(event.newValues['name'], 'Mohamed');
    expect(event.eventTime.isUtc, isTrue);
  });

  test('AuditEvent tolerates absent optional actor and value fields', () {
    final event = AuditEvent.fromMap({
      'id': 'event-2',
      'entity_type': 'session',
      'entity_key': 'session-2',
      'action': 'update',
      'event_time': '2026-12-30T10:00:00Z',
    });

    expect(event.actorId, isNull);
    expect(event.actorName, 'Manager');
    expect(event.oldValues, isEmpty);
    expect(event.newValues, isEmpty);
  });
}
