import '../features/auth/domain/session_models.dart';
import '../features/auth/presentation/bloc/session_bloc.dart';

class OsSheetOutcome<T> {
  const OsSheetOutcome._({required this.completed, this.value});

  const OsSheetOutcome.completed(T value)
    : this._(completed: true, value: value);

  const OsSheetOutcome.aborted() : this._(completed: false);

  final bool completed;
  final T? value;
}

/// Tracks an active system file sheet so the app can fail-closed (lock the
/// manager session immediately on pause) while preserving the underlying page
/// behind an opaque lock screen until the manager unlocks or signs out.
class OsSheetGuard {
  static int _depth = 0;

  static bool get active => _depth > 0;

  static Future<T> run<T>(Future<T> Function() action) async {
    _depth += 1;
    try {
      return await action();
    } finally {
      if (_depth > 0) {
        _depth -= 1;
      }
    }
  }

  /// Runs [action] while keeping the underlying manager route mounted behind
  /// the lock screen if the OS pauses the activity. Never suppresses locking:
  /// if the session locks, waits until the manager explicitly unlocks or signs
  /// out before returning, and aborts if the session is no longer authenticated.
  static Future<OsSheetOutcome<T>> runWithSession<T>(
    SessionBloc sessionBloc,
    Future<T> Function() action,
  ) async {
    _depth += 1;
    try {
      final result = await action();
      if (sessionBloc.isClosed) {
        return const OsSheetOutcome.aborted();
      }
      if (sessionBloc.state.status == AuthStatus.locked) {
        try {
          await sessionBloc.stream.firstWhere(
            (state) => state.status != AuthStatus.locked,
          );
        } catch (_) {
          return const OsSheetOutcome.aborted();
        }
      }
      if (sessionBloc.isClosed ||
          sessionBloc.state.status != AuthStatus.authenticated) {
        return const OsSheetOutcome.aborted();
      }
      return OsSheetOutcome.completed(result);
    } finally {
      if (_depth > 0) {
        _depth -= 1;
      }
    }
  }
}
