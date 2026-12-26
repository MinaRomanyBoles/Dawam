class AlertItem {
  const AlertItem({
    required this.id,
    required this.title,
    required this.detail,
    required this.kind,
    this.reviewId,
  });

  final String id;
  final String title;
  final String detail;
  final String kind;
  final String? reviewId;
}
