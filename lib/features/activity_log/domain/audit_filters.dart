class AuditFilters {
  const AuditFilters({
    this.search = '',
    this.actorId = '',
    this.entityKey = '',
    this.entityType,
    this.action,
    this.from,
    this.to,
  });

  final String search;
  final String actorId;
  final String entityKey;
  final String? entityType;
  final String? action;
  final DateTime? from;
  final DateTime? to;

  bool get isEmpty =>
      search.trim().isEmpty &&
      actorId.trim().isEmpty &&
      entityKey.trim().isEmpty &&
      entityType == null &&
      action == null &&
      from == null &&
      to == null;
}
