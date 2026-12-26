import 'package:dawam/core/time/cairo_time.dart';
import 'package:dawam/features/reviews/domain/correction_instant.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final workday = DateTime.utc(2026, 3, 2);

  test('past workday 17:00 Cairo persists as 15:00 UTC, not today', () {
    final resolved = CorrectionInstant.resolve(
      workday: workday,
      localDate: workday,
      hm: '17:00',
    );
    expect(resolved.utc, DateTime.utc(2026, 3, 2, 15));
    expect(resolved.utcIso, '2026-03-02T15:00:00.000Z');
    expect(
      resolved.utcIso.startsWith(
        DateTime.now().toUtc().toIso8601String().split('T').first,
      ),
      isFalse,
    );
  });

  test('non-Cairo device timezone must not change the persisted instant', () {
    final resolved = CorrectionInstant.resolve(
      workday: workday,
      localDate: workday,
      hm: '17:00',
    );
    expect(resolved.utc.toUtc(), DateTime.utc(2026, 3, 2, 15));
    expect(resolved.workday, workday);
  });

  test('Cairo display of a March correction is 17:00 on the workday', () {
    final resolved = CorrectionInstant.resolve(
      workday: workday,
      localDate: workday,
      hm: '17:00',
    );
    expect(CairoTime.formatHm(resolved.utc), '17:00');
    expect(CairoTime.toCairo(resolved.utc).day, 2);
    expect(CairoTime.toCairo(resolved.utc).month, 3);
    expect(resolved.workday, workday);
  });

  test('overnight 06:00 after a 22:00 start uses the next Cairo date', () {
    final startDay = DateTime.utc(2026, 3, 31);
    final dates = CorrectionInstant.candidateLocalDates(
      workday: startDay,
      startsAtUtc: DateTime.utc(2026, 3, 31, 20),
      endsAtUtc: DateTime.utc(2026, 4, 1, 4),
    );
    expect(dates, [DateTime.utc(2026, 3, 31), DateTime.utc(2026, 4, 1)]);
    final resolved = CorrectionInstant.resolve(
      workday: startDay,
      localDate: DateTime.utc(2026, 4, 1),
      hm: '06:00',
    );
    expect(resolved.utc, DateTime.utc(2026, 4, 1, 4));
    expect(resolved.workday, startDay);
    expect(CairoTime.formatHm(resolved.utc), '06:00');
    expect(CairoTime.formatDate(resolved.utc), '2026-04-01');
  });

  test('July 17:00 uses DST offset UTC+3', () {
    final resolved = CorrectionInstant.resolve(
      workday: DateTime.utc(2026, 7, 15),
      localDate: DateTime.utc(2026, 7, 15),
      hm: '17:00',
    );
    expect(resolved.utc, DateTime.utc(2026, 7, 15, 14));
    expect(CairoTime.formatHm(resolved.utc), '17:00');
    expect(resolved.offset, CairoTime.dstOffset);
  });

  test('DST end on 29 Oct 2026 still uses UTC+3 at 22:00 Cairo', () {
    final utc = DateTime.utc(2026, 10, 29, 19);
    expect(CairoTime.toCairo(utc).hour, 22);
    expect(CairoTime.formatHm(utc), '22:00');
  });

  test('nonexistent spring-forward local time is rejected', () {
    expect(
      CairoTime.isNonexistentLocal(
        localDate: DateTime.utc(2026, 4, 24),
        hm: '00:30',
      ),
      isTrue,
    );
    expect(
      () => CorrectionInstant.resolve(
        workday: DateTime.utc(2026, 4, 23),
        localDate: DateTime.utc(2026, 4, 24),
        hm: '00:30',
      ),
      throwsA(
        isA<CairoTimeException>().having(
          (error) => error.code,
          'code',
          'nonexistent_local_time',
        ),
      ),
    );
  });

  test('incomplete hour-minute text is not a complete Cairo clock', () {
    expect(CairoTime.isCompleteHm('2'), isFalse);
    expect(CairoTime.isCompleteHm('23:'), isFalse);
    expect(CairoTime.isCompleteHm('23:30'), isTrue);
  });

  test('repeated fall-back local time requires an explicit offset', () {
    final date = DateTime.utc(2026, 10, 29);
    expect(CairoTime.isRepeatedLocal(localDate: date, hm: '23:30'), isTrue);
    expect(
      () => CorrectionInstant.resolve(
        workday: date,
        localDate: date,
        hm: '23:30',
      ),
      throwsA(
        isA<CairoTimeException>().having(
          (error) => error.code,
          'code',
          'repeated_local_time',
        ),
      ),
    );
    final dst = CorrectionInstant.resolve(
      workday: date,
      localDate: date,
      hm: '23:30',
      chosenOffset: CairoTime.dstOffset,
    );
    final standard = CorrectionInstant.resolve(
      workday: date,
      localDate: date,
      hm: '23:30',
      chosenOffset: CairoTime.standardOffset,
    );
    expect(dst.utc, DateTime.utc(2026, 10, 29, 20, 30));
    expect(standard.utc, DateTime.utc(2026, 10, 29, 21, 30));
    expect(CairoTime.formatHm(dst.utc), '23:30');
    expect(CairoTime.formatHm(standard.utc), '23:30');
  });

  test(
    'UTC persistence, Cairo display and workday attribution stay separate',
    () {
      final startDay = DateTime.utc(2026, 3, 31);
      final resolved = CorrectionInstant.resolve(
        workday: startDay,
        localDate: DateTime.utc(2026, 4, 1),
        hm: '06:00',
      );
      expect(resolved.utc, DateTime.utc(2026, 4, 1, 4));
      expect(CairoTime.formatHm(resolved.utc), '06:00');
      expect(CairoTime.formatDate(resolved.utc), '2026-04-01');
      expect(resolved.workday.month, 3);
      expect(resolved.workday.day, 31);
      expect(
        resolved.utc.difference(DateTime.utc(2026, 3, 31, 20)),
        const Duration(hours: 8),
      );
    },
  );
}
