import 'package:dawam/features/reviews/domain/time_calculation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final calc = TimeCalculation();
  DateTime t(int h, int m) => DateTime.utc(2026, 12, 10, h, m);
  final shift = ShiftWindow(start: t(9, 0), end: t(17, 0));

  test('example 1 late and gap', () {
    final metrics = calc.calculate(
      shift: shift,
      intervals: [
        WorkInterval(start: t(9, 15), end: t(12, 0)),
        WorkInterval(start: t(13, 0), end: t(17, 30)),
      ],
    );
    expect(formatHmDuration(metrics.recorded), '7:15');
    expect(formatHmDuration(metrics.inside), '6:45');
    expect(formatHmDuration(metrics.overtime), '0:30');
    expect(formatHmDuration(metrics.shortfall), '1:15');
  });

  test('example 2 overlap counted once', () {
    final metrics = calc.calculate(
      shift: shift,
      intervals: [
        WorkInterval(start: t(9, 0), end: t(13, 0)),
        WorkInterval(start: t(12, 0), end: t(17, 0)),
      ],
    );
    expect(formatHmDuration(metrics.recorded), '8:00');
    expect(formatHmDuration(metrics.inside), '8:00');
    expect(formatHmDuration(metrics.overtime), '0:00');
    expect(formatHmDuration(metrics.shortfall), '0:00');
  });

  test('example 3 early leave', () {
    final metrics = calc.calculate(
      shift: shift,
      intervals: [
        WorkInterval(start: t(9, 0), end: t(16, 0)),
        WorkInterval(start: t(18, 0), end: t(19, 0)),
      ],
    );
    expect(formatHmDuration(metrics.recorded), '8:00');
    expect(formatHmDuration(metrics.inside), '7:00');
    expect(formatHmDuration(metrics.overtime), '1:00');
    expect(formatHmDuration(metrics.shortfall), '1:00');
  });

  test('example 4 manager decides late', () {
    final metrics = calc.calculate(
      shift: shift,
      intervals: [
        WorkInterval(start: t(8, 0), end: t(8, 30)),
        WorkInterval(start: t(9, 20), end: t(17, 0)),
      ],
    );
    expect(formatHmDuration(metrics.recorded), '8:10');
    expect(formatHmDuration(metrics.inside), '7:40');
    expect(formatHmDuration(metrics.overtime), '0:30');
    expect(formatHmDuration(metrics.shortfall), '0:20');
    expect(metrics.lateRequiresManualDecision, isTrue);
  });

  test('example 5 absent from shift', () {
    final metrics = calc.calculate(
      shift: shift,
      intervals: [WorkInterval(start: t(18, 0), end: t(21, 0))],
    );
    expect(formatHmDuration(metrics.recorded), '3:00');
    expect(formatHmDuration(metrics.inside), '0:00');
    expect(formatHmDuration(metrics.overtime), '3:00');
    expect(formatHmDuration(metrics.shortfall), '8:00');
    expect(metrics.absent, isTrue);
  });

  test('example 6 mission remains two hours', () {
    final metrics = calc.calculate(
      shift: shift,
      intervals: [WorkInterval(start: t(9, 0), end: t(11, 0))],
      missionCoversPartial: true,
    );
    expect(formatHmDuration(metrics.recorded), '2:00');
    expect(formatHmDuration(metrics.inside), '2:00');
    expect(formatHmDuration(metrics.overtime), '0:00');
    expect(formatHmDuration(metrics.shortfall), '6:00');
  });
}
