import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/auth_repository.dart';
import '../../domain/biometric_gateway.dart';
import '../../domain/session_models.dart';

part 'session_bloc.freezed.dart';

@freezed
sealed class SessionEvent with _$SessionEvent {
  const factory SessionEvent.started() = SessionStarted;
  const factory SessionEvent.signedIn(ManagerIdentity identity) =
      SessionSignedIn;
  const factory SessionEvent.backgrounded() = SessionBackgrounded;
  const factory SessionEvent.unlockRequested() = SessionUnlockRequested;
  const factory SessionEvent.reauthRequested() = SessionReauthRequested;
  const factory SessionEvent.signedOut() = SessionSignedOut;
  const factory SessionEvent.linkReceived(Uri uri) = SessionLinkReceived;
  const factory SessionEvent.verificationPending(String email) =
      SessionVerificationPending;
}

@freezed
sealed class SessionState with _$SessionState {
  const factory SessionState({
    @Default(AuthStatus.unknown) AuthStatus status,
    ManagerIdentity? identity,
    String? pendingEmail,
    String? errorMessage,
    @Default(false) bool busy,
    String? lastProtectedPath,
  }) = _SessionState;
}

class SessionBloc extends Bloc<SessionEvent, SessionState> {
  SessionBloc({
    required AuthRepository authRepository,
    required BiometricGateway biometricGateway,
  }) : _auth = authRepository,
       _biometrics = biometricGateway,
       super(const SessionState()) {
    on<SessionStarted>(_onStarted);
    on<SessionSignedIn>(_onSignedIn);
    on<SessionBackgrounded>(_onBackgrounded);
    on<SessionUnlockRequested>(_onUnlock);
    on<SessionReauthRequested>(_onReauth);
    on<SessionSignedOut>(_onSignedOut);
    on<SessionLinkReceived>(_onLink);
    on<SessionVerificationPending>(_onPending);
  }

  final AuthRepository _auth;
  final BiometricGateway _biometrics;
  String? _handledLink;
  String? _pendingPath;
  static const _pendingKey = 'dawam_pending_auth_path';

  void expectCallback() {
    _pendingPath = '/callback';
    _storePending('/callback');
  }

  void expectRecovery() {
    _pendingPath = '/recovery';
    _storePending('/recovery');
  }

  Future<void> _storePending(String? path) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (path == null) {
        await prefs.remove(_pendingKey);
      } else {
        await prefs.setString(_pendingKey, path);
      }
    } catch (_) {}
  }

  Future<void> _restorePending() async {
    if (_pendingPath != null) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _pendingPath = prefs.getString(_pendingKey);
    } catch (_) {}
  }

  Future<void> _onStarted(
    SessionStarted event,
    Emitter<SessionState> emit,
  ) async {
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      await _restorePending();
      final user = await _auth.currentUser();
      if (user == null) {
        emit(const SessionState(status: AuthStatus.unauthenticated));
        return;
      }
      if (!user.emailConfirmed) {
        expectCallback();
        emit(
          SessionState(
            status: AuthStatus.awaitingVerification,
            identity: user,
            pendingEmail: user.email,
          ),
        );
        return;
      }
      // A restored process must unlock before manager data is shown.
      emit(SessionState(status: AuthStatus.locked, identity: user));
    } catch (error) {
      emit(
        SessionState(
          status: AuthStatus.unauthenticated,
          errorMessage: 'auth_failed',
        ),
      );
    }
  }

  void _onSignedIn(SessionSignedIn event, Emitter<SessionState> emit) {
    emit(
      SessionState(
        status: event.identity.emailConfirmed
            ? AuthStatus.authenticated
            : AuthStatus.awaitingVerification,
        identity: event.identity,
        pendingEmail: event.identity.email,
      ),
    );
  }

  void _onBackgrounded(SessionBackgrounded event, Emitter<SessionState> emit) {
    if (state.status == AuthStatus.authenticated) {
      emit(state.copyWith(status: AuthStatus.locked, busy: false));
    }
  }

  Future<void> _onUnlock(
    SessionUnlockRequested event,
    Emitter<SessionState> emit,
  ) async {
    if (state.status != AuthStatus.locked) {
      return;
    }
    emit(state.copyWith(busy: true, errorMessage: null));
    final ok = await _biometrics.authenticate(reason: 'Unlock Dawam');
    if (ok) {
      emit(state.copyWith(status: AuthStatus.authenticated, busy: false));
    } else {
      emit(state.copyWith(busy: false));
    }
  }

  void _onReauth(SessionReauthRequested event, Emitter<SessionState> emit) {
    emit(const SessionState(status: AuthStatus.unauthenticated));
  }

  Future<void> _onSignedOut(
    SessionSignedOut event,
    Emitter<SessionState> emit,
  ) async {
    try {
      await _auth.signOut();
    } catch (_) {}
    emit(const SessionState(status: AuthStatus.unauthenticated));
  }

  Future<void> _onLink(
    SessionLinkReceived event,
    Emitter<SessionState> emit,
  ) async {
    final uri = event.uri;
    if (uri.scheme != 'dawam') {
      return;
    }
    if (uri.host == 'branch') {
      // Branch QR links never open or restore a manager session.
      return;
    }
    if (uri.host != 'auth') {
      return;
    }
    final key = uri.toString();
    if (_handledLink == key) {
      return;
    }
    final pathOk = uri.path == '/callback' || uri.path == '/recovery';
    final hasProof =
        uri.queryParameters.containsKey('code') ||
        uri.queryParameters.containsKey('access_token') ||
        uri.fragment.contains('access_token') ||
        uri.fragment.contains('code=');
    await _restorePending();
    if (state.status == AuthStatus.awaitingVerification) {
      _pendingPath ??= '/callback';
    }
    if (_pendingPath == null || uri.path != _pendingPath) {
      emit(
        state.copyWith(
          busy: false,
          errorMessage: 'invalid_auth_link',
          status: state.identity == null
              ? AuthStatus.unauthenticated
              : state.status,
        ),
      );
      return;
    }
    if (!pathOk || !hasProof) {
      emit(
        state.copyWith(
          busy: false,
          errorMessage: 'invalid_auth_link',
          status: state.identity == null
              ? AuthStatus.unauthenticated
              : state.status,
        ),
      );
      return;
    }
    _handledLink = key;
    _pendingPath = null;
    await _storePending(null);
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      if (uri.path == '/callback') {
        await _auth.handleAuthCallback(uri);
      } else if (uri.path == '/recovery') {
        await _auth.handleRecoveryCallback(uri);
        emit(state.copyWith(status: AuthStatus.recovering, busy: false));
        return;
      }
      final user = await _auth.currentUser();
      if (user == null) {
        emit(state.copyWith(busy: false));
        return;
      }
      emit(
        SessionState(
          status: user.emailConfirmed
              ? AuthStatus.authenticated
              : AuthStatus.awaitingVerification,
          identity: user,
          pendingEmail: user.email,
        ),
      );
    } catch (error) {
      emit(state.copyWith(busy: false, errorMessage: 'invalid_auth_link'));
    }
  }

  void _onPending(
    SessionVerificationPending event,
    Emitter<SessionState> emit,
  ) {
    expectCallback();
    emit(
      SessionState(
        status: AuthStatus.awaitingVerification,
        pendingEmail: event.email,
      ),
    );
  }
}
