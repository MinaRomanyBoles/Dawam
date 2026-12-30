class AuditEvent {
  const AuditEvent({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.entityType,
    required this.entityKey,
    required this.action,
    required this.eventTime,
    this.reason,
    this.oldValues = const {},
    this.newValues = const {},
  });

  final String id;
  final String? actorId;
  final String actorName;
  final String entityType;
  final String entityKey;
  final String action;
  final String? reason;
  final Map<String, dynamic> oldValues;
  final Map<String, dynamic> newValues;
  final DateTime eventTime;

  factory AuditEvent.fromMap(Map<String, dynamic> row) {
    Map<String, dynamic> values(Object? value) {
      if (value is Map<String, dynamic>) return value;
      if (value is Map) {
        return value.map((key, item) => MapEntry(key.toString(), item));
      }
      return const {};
    }

    final actorId = row['actor_id']?.toString();
    return AuditEvent(
      id: row['id'].toString(),
      actorId: actorId,
      actorName: row['actor_name']?.toString().trim().isNotEmpty == true
          ? row['actor_name'].toString()
          : 'Manager',
      entityType: row['entity_type']?.toString() ?? 'unknown',
      entityKey: row['entity_key']?.toString() ?? '',
      action: row['action']?.toString() ?? 'update',
      reason: row['reason']?.toString(),
      oldValues: values(row['old_values']),
      newValues: values(row['new_values']),
      eventTime: DateTime.parse(row['event_time'].toString()).toUtc(),
    );
  }
}
