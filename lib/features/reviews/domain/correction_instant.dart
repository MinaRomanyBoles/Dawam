import '../../../core/time/cairo_time.dart';

class CorrectionInstant {
  const CorrectionInstant({
    required this.utc,
    required this.localDate,
    required this.cairoHm,
    required this.workday,
    required this.offset,
  });

  final DateTime utc;
  final DateTime localDate;
  final String cairoHm;
  final DateTime workday;
  final Duration offset;

  String get utcIso => utc.toUtc().toIso8601String();

  /// Resolve a manager-entered Cairo wall time against the selected shift date.
  static CorrectionInstant resolve({
    required DateTime workday,
    required DateTime localDate,
    required String hm,
    Duration? chosenOffset,
  }) {
    final utc = CairoTime.utcFromLocal(
      localDate: localDate,
      hm: hm,
      chosenOffset: chosenOffset,
    );
    final readBack = CairoTime.toCairo(utc);
    if (readBack.year != localDate.year ||
        readBack.month != localDate.month ||
        readBack.day != localDate.day ||
        CairoTime.formatHm(utc) != hm.trim()) {
      throw const CairoTimeException('cairo_roundtrip_mismatch');
    }
    return CorrectionInstant(
      utc: utc,
      localDate: DateTime.utc(localDate.year, localDate.month, localDate.day),
      cairoHm: hm.trim(),
      workday: DateTime.utc(workday.year, workday.month, workday.day),
      offset: CairoTime.offsetForUtc(utc),
    );
  }

  /// Calendar dates that belong to this shift in Africa/Cairo.
  static List<DateTime> candidateLocalDates({
    required DateTime workday,
    DateTime? startsAtUtc,
    DateTime? endsAtUtc,
  }) {
    final dates = <String, DateTime>{};
    void add(DateTime value) {
      final key =
          '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
      dates[key] = DateTime.utc(value.year, value.month, value.day);
    }

    add(workday);
    if (startsAtUtc != null) {
      add(CairoTime.cairoDateOnly(startsAtUtc));
    }
    if (endsAtUtc != null) {
      add(CairoTime.cairoDateOnly(endsAtUtc));
    }
    final list = dates.values.toList()..sort((a, b) => a.compareTo(b));
    return list;
  }
}
