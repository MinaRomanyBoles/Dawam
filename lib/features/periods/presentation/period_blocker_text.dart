import '../../../core/l10n/app_localizations.dart';

/// Formats a closure blocker string into a clean localized label without raw
/// SQL or raw Dart map dumps.
String formatPeriodBlocker(AppLocalizations l10n, String raw) {
  var reason = raw.trim();
  String? workday;

  if (reason.contains('|')) {
    final parts = reason.split('|');
    reason = parts.first.trim();
    if (parts.length > 1 && parts[1].trim().isNotEmpty) {
      workday = parts[1].trim();
    }
  } else if (reason.startsWith('{') && reason.endsWith('}')) {
    final reasonMatch = RegExp(r'reason:\s*([a-z_]+)').firstMatch(reason);
    final dayMatch = RegExp(
      r'workday:\s*(\d{4}-\d{2}-\d{2})',
    ).firstMatch(reason);
    if (reasonMatch != null) {
      reason = reasonMatch.group(1)!;
    }
    workday = dayMatch?.group(1);
  }

  final label = switch (reason) {
    'already_closed' => l10n.monthAlreadyClosed,
    'missing_out' => l10n.blockerMissingOut,
    'missing_in' => l10n.blockerMissingIn,
    'open' => l10n.blockerOpenInterval,
    'missing_schedule' => l10n.blockerMissingSchedule,
    'pending_review' => l10n.blockerPendingReview,
    'shift_not_ended' => l10n.blockerShiftNotEnded,
    'due_day_missing' => l10n.blockerDueDayMissing,
    _ => l10n.blockerGeneric,
  };

  if (workday != null && reason != 'already_closed') {
    return '$label ($workday)';
  }
  return label;
}
