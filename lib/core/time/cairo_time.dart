/// Africa/Cairo conversion using the same DST calendar Postgres uses.
/// Display and persistence never use the device timezone or a year-round offset.
class CairoTime {
  static const Duration standardOffset = Duration(hours: 2);
  static const Duration dstOffset = Duration(hours: 3);

  static DateTime toCairo(DateTime utc) {
    final instant = utc.toUtc();
    return instant.add(offsetForUtc(instant));
  }

  static String formatHm(DateTime utc) {
    final local = toCairo(utc);
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String formatDate(DateTime utc) {
    final local = toCairo(utc);
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '${local.year}-$m-$d';
  }

  static DateTime cairoDateOnly(DateTime utc) {
    final local = toCairo(utc);
    return DateTime.utc(local.year, local.month, local.day);
  }

  static Duration offsetForUtc(DateTime utc) {
    final instant = utc.toUtc();
    final year = instant.year;
    final dstStart = _lastWeekdayOfMonth(
      year,
      4,
      DateTime.friday,
    ).subtract(standardOffset);
    // DST ends at 24:00 local on the last Thursday of October.
    final lastThursday = _lastWeekdayOfMonth(year, 10, DateTime.thursday);
    final dstEnd = lastThursday
        .add(const Duration(days: 1))
        .subtract(dstOffset);
    if (!instant.isBefore(dstStart) && instant.isBefore(dstEnd)) {
      return dstOffset;
    }
    return standardOffset;
  }

  /// Valid offsets that reproduce [hour]:[minute] on the Cairo calendar date.
  static List<Duration> offsetsForLocal({
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
  }) {
    final matches = <Duration>[];
    for (final offset in const [standardOffset, dstOffset]) {
      final utc = DateTime.utc(year, month, day, hour, minute).subtract(offset);
      if (offsetForUtc(utc) != offset) {
        continue;
      }
      final local = utc.add(offset);
      if (local.year == year &&
          local.month == month &&
          local.day == day &&
          local.hour == hour &&
          local.minute == minute) {
        matches.add(offset);
      }
    }
    return matches;
  }

  static bool isNonexistentLocal({
    required DateTime localDate,
    required String hm,
  }) {
    final parts = parseHm(hm);
    return offsetsForLocal(
      year: localDate.year,
      month: localDate.month,
      day: localDate.day,
      hour: parts.$1,
      minute: parts.$2,
    ).isEmpty;
  }

  static bool isRepeatedLocal({
    required DateTime localDate,
    required String hm,
  }) {
    final parts = parseHm(hm);
    return offsetsForLocal(
          year: localDate.year,
          month: localDate.month,
          day: localDate.day,
          hour: parts.$1,
          minute: parts.$2,
        ).length >
        1;
  }

  static DateTime utcFromLocal({
    required DateTime localDate,
    required String hm,
    Duration? chosenOffset,
  }) {
    final parts = parseHm(hm);
    final offsets = offsetsForLocal(
      year: localDate.year,
      month: localDate.month,
      day: localDate.day,
      hour: parts.$1,
      minute: parts.$2,
    );
    if (offsets.isEmpty) {
      throw const CairoTimeException('nonexistent_local_time');
    }
    if (offsets.length > 1 && chosenOffset == null) {
      throw const CairoTimeException('repeated_local_time');
    }
    final offset = chosenOffset ?? offsets.single;
    if (!offsets.contains(offset)) {
      throw const CairoTimeException('invalid_offset');
    }
    return DateTime.utc(
      localDate.year,
      localDate.month,
      localDate.day,
      parts.$1,
      parts.$2,
    ).subtract(offset);
  }

  static bool isCompleteHm(String hm) {
    return RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').hasMatch(hm.trim());
  }

  static (int, int) parseHm(String hm) {
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(hm.trim());
    if (match == null) {
      throw const CairoTimeException('invalid_hm');
    }
    return (int.parse(match.group(1)!), int.parse(match.group(2)!));
  }

  static DateTime _lastWeekdayOfMonth(int year, int month, int weekday) {
    var day = DateTime.utc(year, month + 1, 0);
    while (day.weekday != weekday) {
      day = day.subtract(const Duration(days: 1));
    }
    return DateTime.utc(day.year, day.month, day.day);
  }
}

class CairoTimeException implements Exception {
  const CairoTimeException(this.code);
  final String code;

  @override
  String toString() => 'CairoTimeException($code)';
}
