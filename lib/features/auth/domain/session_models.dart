enum AuthStatus {
  unknown,
  unauthenticated,
  awaitingVerification,
  authenticated,
  locked,
  recovering,
}

class ManagerIdentity {
  const ManagerIdentity({
    required this.userId,
    required this.email,
    this.fullName,
    this.emailConfirmed = false,
  });

  final String userId;
  final String email;
  final String? fullName;
  final bool emailConfirmed;
}

class SessionSnapshot {
  const SessionSnapshot({
    required this.status,
    this.identity,
    this.pendingEmail,
    this.errorMessage,
    this.busy = false,
  });

  final AuthStatus status;
  final ManagerIdentity? identity;
  final String? pendingEmail;
  final String? errorMessage;
  final bool busy;

  bool get isManagerSignedIn =>
      status == AuthStatus.authenticated || status == AuthStatus.locked;

  SessionSnapshot copyWith({
    AuthStatus? status,
    ManagerIdentity? identity,
    String? pendingEmail,
    String? errorMessage,
    bool? busy,
    bool clearError = false,
    bool clearIdentity = false,
  }) {
    return SessionSnapshot(
      status: status ?? this.status,
      identity: clearIdentity ? null : identity ?? this.identity,
      pendingEmail: pendingEmail ?? this.pendingEmail,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
      busy: busy ?? this.busy,
    );
  }
}

class AuthLinkIntent {
  const AuthLinkIntent({required this.kind, required this.uri});

  final AuthLinkKind kind;
  final Uri uri;
}

enum AuthLinkKind { callback, recovery, ignored }
