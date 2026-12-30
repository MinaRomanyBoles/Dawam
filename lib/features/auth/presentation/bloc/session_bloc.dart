import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/network/app_failure.dart';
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
  const factory SessionEvent.signInRequested() = SessionSignInRequested;
  const factory SessionEvent.googleSignInRequested() =
      SessionGoogleSignInRequested;
  const factory SessionEvent.registerRequested() = SessionRegisterRequested;
  const factory SessionEvent.resendVerificationRequested() =
      SessionResendVerificationRequested;
  const factory SessionEvent.recoveryRequested() = SessionRecoveryRequested;
  const factory SessionEvent.passwordUpdateRequested() =
      SessionPasswordUpdateRequested;
  const factory SessionEvent.googleLinkRequested() = SessionGoogleLinkRequested;
  const factory SessionEvent.userRefreshRequested() =
      SessionUserRefreshRequested;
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
    on<SessionSignInRequested>(_onSignIn);
    on<SessionGoogleSignInRequested>(_onGoogleSignIn);
    on<SessionRegisterRequested>(_onRegister);
    on<SessionResendVerificationRequested>(_onResendVerification);
    on<SessionRecoveryRequested>(_onRecovery);
    on<SessionPasswordUpdateRequested>(_onPasswordUpdate);
    on<SessionGoogleLinkRequested>(_onGoogleLink);
    on<SessionUserRefreshRequested>(_onUserRefresh);
  }

  final AuthRepository _auth;
  final BiometricGateway _biometrics;
  String? _handledLink;
  String? _pendingPath;
  String? _commandEmail;
  String? _commandPassword;
  String? _commandName;
  bool _signOutAfterPassword = false;
  static const _pendingKey = 'dawam_pending_auth_path';

  void requestSignIn({required String email, required String password}) {
    _commandEmail = email;
    _commandPassword = password;
    add(const SessionSignInRequested());
  }

  void requestGoogleSignIn() {
    expectCallback();
    add(const SessionGoogleSignInRequested());
  }

  void requestRegister({
    required String fullName,
    required String email,
    required String password,
  }) {
    _commandName = fullName;
    _commandEmail = email;
    _commandPassword = password;
    add(const SessionRegisterRequested());
  }

  void requestResendVerification() {
    add(const SessionResendVerificationRequested());
  }

  void requestRecovery(String email) {
    _commandEmail = email;
    expectRecovery();
    add(const SessionRecoveryRequested());
  }

  void requestPasswordUpdate(
    String password, {
    bool signOutAfterSuccess = false,
  }) {
    _commandPassword = password;
    _signOutAfterPassword = signOutAfterSuccess;
    add(const SessionPasswordUpdateRequested());
  }

  void requestGoogleLink() {
    expectCallback();
    add(const SessionGoogleLinkRequested());
  }

  void requestUserRefresh() {
    add(const SessionUserRefreshRequested());
  }

  Future<SessionState> settleCommand() {
    return stream.firstWhere((state) => !state.busy);
  }

  void _clearCommandSecrets() {
    _commandEmail = null;
    _commandPassword = null;
    _commandName = null;
    _signOutAfterPassword = false;
  }

  String _authErrorCode(Object error) {
    if (error is AppFailure && error.kind == FailureKind.config) {
      return 'config_missing';
    }
    return 'auth_failed';
  }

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

  Future<void> _onSignIn(
    SessionSignInRequested event,
    Emitter<SessionState> emit,
  ) async {
    final email = _commandEmail;
    final password = _commandPassword;
    _clearCommandSecrets();
    if (email == null || password == null) {
      return;
    }
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      final identity = await _auth.signIn(email: email, password: password);
      emit(
        SessionState(
          status: identity.emailConfirmed
              ? AuthStatus.authenticated
              : AuthStatus.awaitingVerification,
          identity: identity,
          pendingEmail: identity.email,
        ),
      );
    } catch (error) {
      emit(state.copyWith(busy: false, errorMessage: _authErrorCode(error)));
    }
  }

  Future<void> _onGoogleSignIn(
    SessionGoogleSignInRequested event,
    Emitter<SessionState> emit,
  ) async {
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      await _auth.signInWithGoogle();
      emit(state.copyWith(busy: false));
    } catch (error) {
      emit(state.copyWith(busy: false, errorMessage: _authErrorCode(error)));
    }
  }

  Future<void> _onRegister(
    SessionRegisterRequested event,
    Emitter<SessionState> emit,
  ) async {
    final fullName = _commandName;
    final email = _commandEmail;
    final password = _commandPassword;
    _clearCommandSecrets();
    if (fullName == null || email == null || password == null) {
      return;
    }
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      await _auth.register(
        fullName: fullName,
        email: email,
        password: password,
      );
      expectCallback();
      emit(
        SessionState(
          status: AuthStatus.awaitingVerification,
          pendingEmail: email,
        ),
      );
    } catch (error) {
      emit(state.copyWith(busy: false, errorMessage: _authErrorCode(error)));
    }
  }

  Future<void> _onResendVerification(
    SessionResendVerificationRequested event,
    Emitter<SessionState> emit,
  ) async {
    final email = state.pendingEmail;
    if (email == null || email.isEmpty) {
      return;
    }
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      await _auth.resendVerification(email);
      emit(state.copyWith(busy: false));
    } catch (error) {
      emit(state.copyWith(busy: false, errorMessage: _authErrorCode(error)));
    }
  }

  Future<void> _onRecovery(
    SessionRecoveryRequested event,
    Emitter<SessionState> emit,
  ) async {
    final email = _commandEmail;
    _clearCommandSecrets();
    if (email == null || email.isEmpty) {
      return;
    }
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      await _auth.sendRecovery(email);
      emit(state.copyWith(busy: false, pendingEmail: email));
    } catch (error) {
      emit(state.copyWith(busy: false, errorMessage: _authErrorCode(error)));
    }
  }

  Future<void> _onPasswordUpdate(
    SessionPasswordUpdateRequested event,
    Emitter<SessionState> emit,
  ) async {
    final password = _commandPassword;
    final signOutAfterSuccess = _signOutAfterPassword;
    _clearCommandSecrets();
    if (password == null || password.isEmpty) {
      return;
    }
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      await _auth.updatePassword(password);
      if (signOutAfterSuccess) {
        try {
          await _auth.signOut();
        } catch (_) {}
        emit(const SessionState(status: AuthStatus.unauthenticated));
        return;
      }
      emit(state.copyWith(busy: false));
    } catch (error) {
      emit(state.copyWith(busy: false, errorMessage: _authErrorCode(error)));
    }
  }

  Future<void> _onGoogleLink(
    SessionGoogleLinkRequested event,
    Emitter<SessionState> emit,
  ) async {
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      await _auth.linkGoogle();
      emit(state.copyWith(busy: false));
    } catch (error) {
      emit(state.copyWith(busy: false, errorMessage: _authErrorCode(error)));
    }
  }

  Future<void> _onUserRefresh(
    SessionUserRefreshRequested event,
    Emitter<SessionState> emit,
  ) async {
    emit(state.copyWith(busy: true, errorMessage: null));
    try {
      final user = await _auth.currentUser();
      if (user == null) {
        emit(const SessionState(status: AuthStatus.unauthenticated));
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
      emit(state.copyWith(busy: false, errorMessage: _authErrorCode(error)));
    }
  }
}
