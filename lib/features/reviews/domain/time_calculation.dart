class WorkInterval {
  const WorkInterval({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  Duration get duration => end.difference(start);
}

class ShiftWindow {
  const ShiftWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  Duration get duration => end.difference(start);
}

class TimeMetrics {
  const TimeMetrics({
    required this.recorded,
    required this.inside,
    required this.overtime,
    required this.shortfall,
    required this.late,
    required this.earlyLeave,
    required this.gaps,
    required this.absent,
    required this.lateRequiresManualDecision,
  });

  final Duration recorded;
  final Duration inside;
  final Duration overtime;
  final Duration shortfall;
  final Duration late;
  final Duration earlyLeave;
  final Duration gaps;
  final bool absent;
  final bool lateRequiresManualDecision;
}

class TimeCalculation {
  TimeMetrics calculate({
    required ShiftWindow shift,
    required List<WorkInterval> intervals,
    bool missionCoversPartial = false,
  }) {
    final merged = _merge(
      intervals.where((i) => i.end.isAfter(i.start)).toList(),
    );
    final recorded = _sum(merged.map((i) => i.duration));
    final clipped = merged
        .map((i) => _intersect(i, shift))
        .whereType<WorkInterval>()
        .toList();
    final inside = _sum(clipped.map((i) => i.duration));

    var before = Duration.zero;
    var after = Duration.zero;
    for (final interval in merged) {
      if (interval.start.isBefore(shift.start)) {
        final end = interval.end.isBefore(shift.start)
            ? interval.end
            : shift.start;
        if (end.isAfter(interval.start)) {
          before += end.difference(interval.start);
        }
      }
      if (interval.end.isAfter(shift.end)) {
        final start = interval.start.isAfter(shift.end)
            ? interval.start
            : shift.end;
        if (interval.end.isAfter(start)) {
          after += interval.end.difference(start);
        }
      }
    }
    final overtime = before + after;

    var gaps = Duration.zero;
    for (var i = 1; i < clipped.length; i++) {
      final previous = clipped[i - 1];
      final current = clipped[i];
      if (current.start.isAfter(previous.end)) {
        gaps += current.start.difference(previous.end);
      }
    }

    final covered = inside;
    var shortfall = shift.duration - covered;
    if (shortfall.isNegative) {
      shortfall = Duration.zero;
    }

    final leftBeforeStartThenReturnedLate =
        merged.length >= 2 &&
        merged.first.end.isBefore(shift.start) &&
        merged[1].start.isAfter(shift.start);

    Duration late = Duration.zero;
    if (clipped.isNotEmpty && clipped.first.start.isAfter(shift.start)) {
      late = clipped.first.start.difference(shift.start);
    }

    Duration earlyLeave = Duration.zero;
    if (clipped.isNotEmpty && clipped.last.end.isBefore(shift.end)) {
      earlyLeave = shift.end.difference(clipped.last.end);
    }

    return TimeMetrics(
      recorded: recorded,
      inside: inside,
      overtime: overtime,
      shortfall: shortfall,
      late: late,
      earlyLeave: earlyLeave,
      gaps: gaps,
      absent: inside == Duration.zero && merged.isNotEmpty,
      lateRequiresManualDecision: leftBeforeStartThenReturnedLate,
    );
  }

  List<WorkInterval> _merge(List<WorkInterval> input) {
    if (input.isEmpty) {
      return const [];
    }
    final sorted = [...input]..sort((a, b) => a.start.compareTo(b.start));
    final out = <WorkInterval>[sorted.first];
    for (var i = 1; i < sorted.length; i++) {
      final last = out.last;
      final current = sorted[i];
      if (!current.start.isAfter(last.end)) {
        final end = current.end.isAfter(last.end) ? current.end : last.end;
        out[out.length - 1] = WorkInterval(start: last.start, end: end);
      } else {
        out.add(current);
      }
    }
    return out;
  }

  WorkInterval? _intersect(WorkInterval interval, ShiftWindow shift) {
    final start = interval.start.isAfter(shift.start)
        ? interval.start
        : shift.start;
    final end = interval.end.isBefore(shift.end) ? interval.end : shift.end;
    if (!end.isAfter(start)) {
      return null;
    }
    return WorkInterval(start: start, end: end);
  }

  Duration _sum(Iterable<Duration> values) {
    return values.fold(Duration.zero, (a, b) => a + b);
  }
}

String formatHmDuration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  return '${hours.toString().padLeft(1, '0')}:${minutes.toString().padLeft(2, '0')}';
}
