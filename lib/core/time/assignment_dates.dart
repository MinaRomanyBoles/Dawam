/// Resolve assignment ranges against a Cairo calendar day.
bool assignmentActiveOn(Object? rawRange, DateTime cairoDay) {
  final text = rawRange?.toString().trim() ?? '';
  if (text.isEmpty) {
    return false;
  }
  final match = RegExp(r'^[\[\(]([^,]*),([^\]\)]*)[\]\)]$').firstMatch(text);
  if (match == null) {
    return false;
  }
  final startRaw = match.group(1)?.trim() ?? '';
  final endRaw = match.group(2)?.trim() ?? '';
  final day = DateTime.utc(cairoDay.year, cairoDay.month, cairoDay.day);
  if (startRaw.isNotEmpty) {
    final start = DateTime.tryParse(startRaw);
    if (start == null) {
      return false;
    }
    final startDay = DateTime.utc(start.year, start.month, start.day);
    final inclusiveStart = text.startsWith('[');
    if (inclusiveStart ? day.isBefore(startDay) : !day.isAfter(startDay)) {
      return false;
    }
  }
  if (endRaw.isNotEmpty) {
    final end = DateTime.tryParse(endRaw);
    if (end == null) {
      return false;
    }
    final endDay = DateTime.utc(end.year, end.month, end.day);
    final inclusiveEnd = text.endsWith(']');
    if (inclusiveEnd ? day.isAfter(endDay) : !day.isBefore(endDay)) {
      return false;
    }
  }
  return true;
}
