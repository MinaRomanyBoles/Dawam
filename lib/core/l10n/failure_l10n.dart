import 'package:flutter/widgets.dart';

import '../network/app_failure.dart';
import 'l10n.dart';

String localizeFailure(BuildContext context, Object? error) {
  final l10n = context.l10n;
  if (error is AppFailure) {
    return switch (error.code) {
      'period_closed' => l10n.periodClosed,
      'version_conflict' => l10n.versionConflict,
      'closure_stale' || 'closure_inactive' => l10n.closureStaleReload,
      'schedule_conflict' => l10n.scheduleConflict,
      'config_missing' => l10n.configMissing,
      'location_denied' => l10n.locationDenied,
      'location_disabled' => l10n.locationDisabled,
      'location_stale' => l10n.locationStale,
      'location_weak' => l10n.gpsWeak,
      'gps_failed' => l10n.gpsFailed,
      'policy_changed' => l10n.policyChangedRetry,
      'location_config_invalid' => l10n.locationConfigInvalid,
      'offline' => l10n.offlineTitle,
      'invalid_auth_link' => l10n.genericAuthError,
      'backend_upgrade_required' => l10n.backendUpgradeRequired,
      'employee_required' ||
      'employee_scope' ||
      'employee_unassigned' => l10n.scheduleEmployeeRequired,
      'branch_required' ||
      'branch_scope' ||
      'employee_branch_mismatch' => l10n.scheduleBranchRequired,
      'open_attendance' => l10n.transferBlocked,
      _ => l10n.errorTitle,
    };
  }
  return l10n.errorTitle;
}
