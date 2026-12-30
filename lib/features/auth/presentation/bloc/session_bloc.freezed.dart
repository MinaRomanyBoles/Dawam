// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'session_bloc.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$SessionEvent {





@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionEvent);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent()';
}


}

/// @nodoc
class $SessionEventCopyWith<$Res>  {
$SessionEventCopyWith(SessionEvent _, $Res Function(SessionEvent) __);
}


/// Adds pattern-matching-related methods to [SessionEvent].
extension SessionEventPatterns on SessionEvent {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( SessionStarted value)?  started,TResult Function( SessionSignedIn value)?  signedIn,TResult Function( SessionBackgrounded value)?  backgrounded,TResult Function( SessionUnlockRequested value)?  unlockRequested,TResult Function( SessionReauthRequested value)?  reauthRequested,TResult Function( SessionSignedOut value)?  signedOut,TResult Function( SessionLinkReceived value)?  linkReceived,TResult Function( SessionVerificationPending value)?  verificationPending,TResult Function( SessionSignInRequested value)?  signInRequested,TResult Function( SessionGoogleSignInRequested value)?  googleSignInRequested,TResult Function( SessionRegisterRequested value)?  registerRequested,TResult Function( SessionResendVerificationRequested value)?  resendVerificationRequested,TResult Function( SessionRecoveryRequested value)?  recoveryRequested,TResult Function( SessionPasswordUpdateRequested value)?  passwordUpdateRequested,TResult Function( SessionGoogleLinkRequested value)?  googleLinkRequested,TResult Function( SessionUserRefreshRequested value)?  userRefreshRequested,required TResult orElse(),}){
final _that = this;
switch (_that) {
case SessionStarted() when started != null:
return started(_that);case SessionSignedIn() when signedIn != null:
return signedIn(_that);case SessionBackgrounded() when backgrounded != null:
return backgrounded(_that);case SessionUnlockRequested() when unlockRequested != null:
return unlockRequested(_that);case SessionReauthRequested() when reauthRequested != null:
return reauthRequested(_that);case SessionSignedOut() when signedOut != null:
return signedOut(_that);case SessionLinkReceived() when linkReceived != null:
return linkReceived(_that);case SessionVerificationPending() when verificationPending != null:
return verificationPending(_that);case SessionSignInRequested() when signInRequested != null:
return signInRequested(_that);case SessionGoogleSignInRequested() when googleSignInRequested != null:
return googleSignInRequested(_that);case SessionRegisterRequested() when registerRequested != null:
return registerRequested(_that);case SessionResendVerificationRequested() when resendVerificationRequested != null:
return resendVerificationRequested(_that);case SessionRecoveryRequested() when recoveryRequested != null:
return recoveryRequested(_that);case SessionPasswordUpdateRequested() when passwordUpdateRequested != null:
return passwordUpdateRequested(_that);case SessionGoogleLinkRequested() when googleLinkRequested != null:
return googleLinkRequested(_that);case SessionUserRefreshRequested() when userRefreshRequested != null:
return userRefreshRequested(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( SessionStarted value)  started,required TResult Function( SessionSignedIn value)  signedIn,required TResult Function( SessionBackgrounded value)  backgrounded,required TResult Function( SessionUnlockRequested value)  unlockRequested,required TResult Function( SessionReauthRequested value)  reauthRequested,required TResult Function( SessionSignedOut value)  signedOut,required TResult Function( SessionLinkReceived value)  linkReceived,required TResult Function( SessionVerificationPending value)  verificationPending,required TResult Function( SessionSignInRequested value)  signInRequested,required TResult Function( SessionGoogleSignInRequested value)  googleSignInRequested,required TResult Function( SessionRegisterRequested value)  registerRequested,required TResult Function( SessionResendVerificationRequested value)  resendVerificationRequested,required TResult Function( SessionRecoveryRequested value)  recoveryRequested,required TResult Function( SessionPasswordUpdateRequested value)  passwordUpdateRequested,required TResult Function( SessionGoogleLinkRequested value)  googleLinkRequested,required TResult Function( SessionUserRefreshRequested value)  userRefreshRequested,}){
final _that = this;
switch (_that) {
case SessionStarted():
return started(_that);case SessionSignedIn():
return signedIn(_that);case SessionBackgrounded():
return backgrounded(_that);case SessionUnlockRequested():
return unlockRequested(_that);case SessionReauthRequested():
return reauthRequested(_that);case SessionSignedOut():
return signedOut(_that);case SessionLinkReceived():
return linkReceived(_that);case SessionVerificationPending():
return verificationPending(_that);case SessionSignInRequested():
return signInRequested(_that);case SessionGoogleSignInRequested():
return googleSignInRequested(_that);case SessionRegisterRequested():
return registerRequested(_that);case SessionResendVerificationRequested():
return resendVerificationRequested(_that);case SessionRecoveryRequested():
return recoveryRequested(_that);case SessionPasswordUpdateRequested():
return passwordUpdateRequested(_that);case SessionGoogleLinkRequested():
return googleLinkRequested(_that);case SessionUserRefreshRequested():
return userRefreshRequested(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( SessionStarted value)?  started,TResult? Function( SessionSignedIn value)?  signedIn,TResult? Function( SessionBackgrounded value)?  backgrounded,TResult? Function( SessionUnlockRequested value)?  unlockRequested,TResult? Function( SessionReauthRequested value)?  reauthRequested,TResult? Function( SessionSignedOut value)?  signedOut,TResult? Function( SessionLinkReceived value)?  linkReceived,TResult? Function( SessionVerificationPending value)?  verificationPending,TResult? Function( SessionSignInRequested value)?  signInRequested,TResult? Function( SessionGoogleSignInRequested value)?  googleSignInRequested,TResult? Function( SessionRegisterRequested value)?  registerRequested,TResult? Function( SessionResendVerificationRequested value)?  resendVerificationRequested,TResult? Function( SessionRecoveryRequested value)?  recoveryRequested,TResult? Function( SessionPasswordUpdateRequested value)?  passwordUpdateRequested,TResult? Function( SessionGoogleLinkRequested value)?  googleLinkRequested,TResult? Function( SessionUserRefreshRequested value)?  userRefreshRequested,}){
final _that = this;
switch (_that) {
case SessionStarted() when started != null:
return started(_that);case SessionSignedIn() when signedIn != null:
return signedIn(_that);case SessionBackgrounded() when backgrounded != null:
return backgrounded(_that);case SessionUnlockRequested() when unlockRequested != null:
return unlockRequested(_that);case SessionReauthRequested() when reauthRequested != null:
return reauthRequested(_that);case SessionSignedOut() when signedOut != null:
return signedOut(_that);case SessionLinkReceived() when linkReceived != null:
return linkReceived(_that);case SessionVerificationPending() when verificationPending != null:
return verificationPending(_that);case SessionSignInRequested() when signInRequested != null:
return signInRequested(_that);case SessionGoogleSignInRequested() when googleSignInRequested != null:
return googleSignInRequested(_that);case SessionRegisterRequested() when registerRequested != null:
return registerRequested(_that);case SessionResendVerificationRequested() when resendVerificationRequested != null:
return resendVerificationRequested(_that);case SessionRecoveryRequested() when recoveryRequested != null:
return recoveryRequested(_that);case SessionPasswordUpdateRequested() when passwordUpdateRequested != null:
return passwordUpdateRequested(_that);case SessionGoogleLinkRequested() when googleLinkRequested != null:
return googleLinkRequested(_that);case SessionUserRefreshRequested() when userRefreshRequested != null:
return userRefreshRequested(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  started,TResult Function( ManagerIdentity identity)?  signedIn,TResult Function()?  backgrounded,TResult Function()?  unlockRequested,TResult Function()?  reauthRequested,TResult Function()?  signedOut,TResult Function( Uri uri)?  linkReceived,TResult Function( String email)?  verificationPending,TResult Function()?  signInRequested,TResult Function()?  googleSignInRequested,TResult Function()?  registerRequested,TResult Function()?  resendVerificationRequested,TResult Function()?  recoveryRequested,TResult Function()?  passwordUpdateRequested,TResult Function()?  googleLinkRequested,TResult Function()?  userRefreshRequested,required TResult orElse(),}) {final _that = this;
switch (_that) {
case SessionStarted() when started != null:
return started();case SessionSignedIn() when signedIn != null:
return signedIn(_that.identity);case SessionBackgrounded() when backgrounded != null:
return backgrounded();case SessionUnlockRequested() when unlockRequested != null:
return unlockRequested();case SessionReauthRequested() when reauthRequested != null:
return reauthRequested();case SessionSignedOut() when signedOut != null:
return signedOut();case SessionLinkReceived() when linkReceived != null:
return linkReceived(_that.uri);case SessionVerificationPending() when verificationPending != null:
return verificationPending(_that.email);case SessionSignInRequested() when signInRequested != null:
return signInRequested();case SessionGoogleSignInRequested() when googleSignInRequested != null:
return googleSignInRequested();case SessionRegisterRequested() when registerRequested != null:
return registerRequested();case SessionResendVerificationRequested() when resendVerificationRequested != null:
return resendVerificationRequested();case SessionRecoveryRequested() when recoveryRequested != null:
return recoveryRequested();case SessionPasswordUpdateRequested() when passwordUpdateRequested != null:
return passwordUpdateRequested();case SessionGoogleLinkRequested() when googleLinkRequested != null:
return googleLinkRequested();case SessionUserRefreshRequested() when userRefreshRequested != null:
return userRefreshRequested();case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  started,required TResult Function( ManagerIdentity identity)  signedIn,required TResult Function()  backgrounded,required TResult Function()  unlockRequested,required TResult Function()  reauthRequested,required TResult Function()  signedOut,required TResult Function( Uri uri)  linkReceived,required TResult Function( String email)  verificationPending,required TResult Function()  signInRequested,required TResult Function()  googleSignInRequested,required TResult Function()  registerRequested,required TResult Function()  resendVerificationRequested,required TResult Function()  recoveryRequested,required TResult Function()  passwordUpdateRequested,required TResult Function()  googleLinkRequested,required TResult Function()  userRefreshRequested,}) {final _that = this;
switch (_that) {
case SessionStarted():
return started();case SessionSignedIn():
return signedIn(_that.identity);case SessionBackgrounded():
return backgrounded();case SessionUnlockRequested():
return unlockRequested();case SessionReauthRequested():
return reauthRequested();case SessionSignedOut():
return signedOut();case SessionLinkReceived():
return linkReceived(_that.uri);case SessionVerificationPending():
return verificationPending(_that.email);case SessionSignInRequested():
return signInRequested();case SessionGoogleSignInRequested():
return googleSignInRequested();case SessionRegisterRequested():
return registerRequested();case SessionResendVerificationRequested():
return resendVerificationRequested();case SessionRecoveryRequested():
return recoveryRequested();case SessionPasswordUpdateRequested():
return passwordUpdateRequested();case SessionGoogleLinkRequested():
return googleLinkRequested();case SessionUserRefreshRequested():
return userRefreshRequested();}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  started,TResult? Function( ManagerIdentity identity)?  signedIn,TResult? Function()?  backgrounded,TResult? Function()?  unlockRequested,TResult? Function()?  reauthRequested,TResult? Function()?  signedOut,TResult? Function( Uri uri)?  linkReceived,TResult? Function( String email)?  verificationPending,TResult? Function()?  signInRequested,TResult? Function()?  googleSignInRequested,TResult? Function()?  registerRequested,TResult? Function()?  resendVerificationRequested,TResult? Function()?  recoveryRequested,TResult? Function()?  passwordUpdateRequested,TResult? Function()?  googleLinkRequested,TResult? Function()?  userRefreshRequested,}) {final _that = this;
switch (_that) {
case SessionStarted() when started != null:
return started();case SessionSignedIn() when signedIn != null:
return signedIn(_that.identity);case SessionBackgrounded() when backgrounded != null:
return backgrounded();case SessionUnlockRequested() when unlockRequested != null:
return unlockRequested();case SessionReauthRequested() when reauthRequested != null:
return reauthRequested();case SessionSignedOut() when signedOut != null:
return signedOut();case SessionLinkReceived() when linkReceived != null:
return linkReceived(_that.uri);case SessionVerificationPending() when verificationPending != null:
return verificationPending(_that.email);case SessionSignInRequested() when signInRequested != null:
return signInRequested();case SessionGoogleSignInRequested() when googleSignInRequested != null:
return googleSignInRequested();case SessionRegisterRequested() when registerRequested != null:
return registerRequested();case SessionResendVerificationRequested() when resendVerificationRequested != null:
return resendVerificationRequested();case SessionRecoveryRequested() when recoveryRequested != null:
return recoveryRequested();case SessionPasswordUpdateRequested() when passwordUpdateRequested != null:
return passwordUpdateRequested();case SessionGoogleLinkRequested() when googleLinkRequested != null:
return googleLinkRequested();case SessionUserRefreshRequested() when userRefreshRequested != null:
return userRefreshRequested();case _:
  return null;

}
}

}

/// @nodoc


class SessionStarted implements SessionEvent {
  const SessionStarted();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionStarted);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.started()';
}


}




/// @nodoc


class SessionSignedIn implements SessionEvent {
  const SessionSignedIn(this.identity);
  

 final  ManagerIdentity identity;

/// Create a copy of SessionEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SessionSignedInCopyWith<SessionSignedIn> get copyWith => _$SessionSignedInCopyWithImpl<SessionSignedIn>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionSignedIn&&(identical(other.identity, identity) || other.identity == identity));
}


@override
int get hashCode => Object.hash(runtimeType,identity);

@override
String toString() {
  return 'SessionEvent.signedIn(identity: $identity)';
}


}

/// @nodoc
abstract mixin class $SessionSignedInCopyWith<$Res> implements $SessionEventCopyWith<$Res> {
  factory $SessionSignedInCopyWith(SessionSignedIn value, $Res Function(SessionSignedIn) _then) = _$SessionSignedInCopyWithImpl;
@useResult
$Res call({
 ManagerIdentity identity
});




}
/// @nodoc
class _$SessionSignedInCopyWithImpl<$Res>
    implements $SessionSignedInCopyWith<$Res> {
  _$SessionSignedInCopyWithImpl(this._self, this._then);

  final SessionSignedIn _self;
  final $Res Function(SessionSignedIn) _then;

/// Create a copy of SessionEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? identity = null,}) {
  return _then(SessionSignedIn(
null == identity ? _self.identity : identity // ignore: cast_nullable_to_non_nullable
as ManagerIdentity,
  ));
}


}

/// @nodoc


class SessionBackgrounded implements SessionEvent {
  const SessionBackgrounded();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionBackgrounded);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.backgrounded()';
}


}




/// @nodoc


class SessionUnlockRequested implements SessionEvent {
  const SessionUnlockRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionUnlockRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.unlockRequested()';
}


}




/// @nodoc


class SessionReauthRequested implements SessionEvent {
  const SessionReauthRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionReauthRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.reauthRequested()';
}


}




/// @nodoc


class SessionSignedOut implements SessionEvent {
  const SessionSignedOut();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionSignedOut);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.signedOut()';
}


}




/// @nodoc


class SessionLinkReceived implements SessionEvent {
  const SessionLinkReceived(this.uri);
  

 final  Uri uri;

/// Create a copy of SessionEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SessionLinkReceivedCopyWith<SessionLinkReceived> get copyWith => _$SessionLinkReceivedCopyWithImpl<SessionLinkReceived>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionLinkReceived&&(identical(other.uri, uri) || other.uri == uri));
}


@override
int get hashCode => Object.hash(runtimeType,uri);

@override
String toString() {
  return 'SessionEvent.linkReceived(uri: $uri)';
}


}

/// @nodoc
abstract mixin class $SessionLinkReceivedCopyWith<$Res> implements $SessionEventCopyWith<$Res> {
  factory $SessionLinkReceivedCopyWith(SessionLinkReceived value, $Res Function(SessionLinkReceived) _then) = _$SessionLinkReceivedCopyWithImpl;
@useResult
$Res call({
 Uri uri
});




}
/// @nodoc
class _$SessionLinkReceivedCopyWithImpl<$Res>
    implements $SessionLinkReceivedCopyWith<$Res> {
  _$SessionLinkReceivedCopyWithImpl(this._self, this._then);

  final SessionLinkReceived _self;
  final $Res Function(SessionLinkReceived) _then;

/// Create a copy of SessionEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? uri = null,}) {
  return _then(SessionLinkReceived(
null == uri ? _self.uri : uri // ignore: cast_nullable_to_non_nullable
as Uri,
  ));
}


}

/// @nodoc


class SessionVerificationPending implements SessionEvent {
  const SessionVerificationPending(this.email);
  

 final  String email;

/// Create a copy of SessionEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SessionVerificationPendingCopyWith<SessionVerificationPending> get copyWith => _$SessionVerificationPendingCopyWithImpl<SessionVerificationPending>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionVerificationPending&&(identical(other.email, email) || other.email == email));
}


@override
int get hashCode => Object.hash(runtimeType,email);

@override
String toString() {
  return 'SessionEvent.verificationPending(email: $email)';
}


}

/// @nodoc
abstract mixin class $SessionVerificationPendingCopyWith<$Res> implements $SessionEventCopyWith<$Res> {
  factory $SessionVerificationPendingCopyWith(SessionVerificationPending value, $Res Function(SessionVerificationPending) _then) = _$SessionVerificationPendingCopyWithImpl;
@useResult
$Res call({
 String email
});




}
/// @nodoc
class _$SessionVerificationPendingCopyWithImpl<$Res>
    implements $SessionVerificationPendingCopyWith<$Res> {
  _$SessionVerificationPendingCopyWithImpl(this._self, this._then);

  final SessionVerificationPending _self;
  final $Res Function(SessionVerificationPending) _then;

/// Create a copy of SessionEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? email = null,}) {
  return _then(SessionVerificationPending(
null == email ? _self.email : email // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class SessionSignInRequested implements SessionEvent {
  const SessionSignInRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionSignInRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.signInRequested()';
}


}




/// @nodoc


class SessionGoogleSignInRequested implements SessionEvent {
  const SessionGoogleSignInRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionGoogleSignInRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.googleSignInRequested()';
}


}




/// @nodoc


class SessionRegisterRequested implements SessionEvent {
  const SessionRegisterRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionRegisterRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.registerRequested()';
}


}




/// @nodoc


class SessionResendVerificationRequested implements SessionEvent {
  const SessionResendVerificationRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionResendVerificationRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.resendVerificationRequested()';
}


}




/// @nodoc


class SessionRecoveryRequested implements SessionEvent {
  const SessionRecoveryRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionRecoveryRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.recoveryRequested()';
}


}




/// @nodoc


class SessionPasswordUpdateRequested implements SessionEvent {
  const SessionPasswordUpdateRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionPasswordUpdateRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.passwordUpdateRequested()';
}


}




/// @nodoc


class SessionGoogleLinkRequested implements SessionEvent {
  const SessionGoogleLinkRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionGoogleLinkRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.googleLinkRequested()';
}


}




/// @nodoc


class SessionUserRefreshRequested implements SessionEvent {
  const SessionUserRefreshRequested();
  






@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionUserRefreshRequested);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
  return 'SessionEvent.userRefreshRequested()';
}


}




/// @nodoc
mixin _$SessionState {

 AuthStatus get status; ManagerIdentity? get identity; String? get pendingEmail; String? get errorMessage; bool get busy; String? get lastProtectedPath;
/// Create a copy of SessionState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SessionStateCopyWith<SessionState> get copyWith => _$SessionStateCopyWithImpl<SessionState>(this as SessionState, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SessionState&&(identical(other.status, status) || other.status == status)&&(identical(other.identity, identity) || other.identity == identity)&&(identical(other.pendingEmail, pendingEmail) || other.pendingEmail == pendingEmail)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.busy, busy) || other.busy == busy)&&(identical(other.lastProtectedPath, lastProtectedPath) || other.lastProtectedPath == lastProtectedPath));
}


@override
int get hashCode => Object.hash(runtimeType,status,identity,pendingEmail,errorMessage,busy,lastProtectedPath);

@override
String toString() {
  return 'SessionState(status: $status, identity: $identity, pendingEmail: $pendingEmail, errorMessage: $errorMessage, busy: $busy, lastProtectedPath: $lastProtectedPath)';
}


}

/// @nodoc
abstract mixin class $SessionStateCopyWith<$Res>  {
  factory $SessionStateCopyWith(SessionState value, $Res Function(SessionState) _then) = _$SessionStateCopyWithImpl;
@useResult
$Res call({
 AuthStatus status, ManagerIdentity? identity, String? pendingEmail, String? errorMessage, bool busy, String? lastProtectedPath
});




}
/// @nodoc
class _$SessionStateCopyWithImpl<$Res>
    implements $SessionStateCopyWith<$Res> {
  _$SessionStateCopyWithImpl(this._self, this._then);

  final SessionState _self;
  final $Res Function(SessionState) _then;

/// Create a copy of SessionState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? identity = freezed,Object? pendingEmail = freezed,Object? errorMessage = freezed,Object? busy = null,Object? lastProtectedPath = freezed,}) {
  return _then(_self.copyWith(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AuthStatus,identity: freezed == identity ? _self.identity : identity // ignore: cast_nullable_to_non_nullable
as ManagerIdentity?,pendingEmail: freezed == pendingEmail ? _self.pendingEmail : pendingEmail // ignore: cast_nullable_to_non_nullable
as String?,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,busy: null == busy ? _self.busy : busy // ignore: cast_nullable_to_non_nullable
as bool,lastProtectedPath: freezed == lastProtectedPath ? _self.lastProtectedPath : lastProtectedPath // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [SessionState].
extension SessionStatePatterns on SessionState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SessionState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SessionState() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SessionState value)  $default,){
final _that = this;
switch (_that) {
case _SessionState():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SessionState value)?  $default,){
final _that = this;
switch (_that) {
case _SessionState() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( AuthStatus status,  ManagerIdentity? identity,  String? pendingEmail,  String? errorMessage,  bool busy,  String? lastProtectedPath)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SessionState() when $default != null:
return $default(_that.status,_that.identity,_that.pendingEmail,_that.errorMessage,_that.busy,_that.lastProtectedPath);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( AuthStatus status,  ManagerIdentity? identity,  String? pendingEmail,  String? errorMessage,  bool busy,  String? lastProtectedPath)  $default,) {final _that = this;
switch (_that) {
case _SessionState():
return $default(_that.status,_that.identity,_that.pendingEmail,_that.errorMessage,_that.busy,_that.lastProtectedPath);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( AuthStatus status,  ManagerIdentity? identity,  String? pendingEmail,  String? errorMessage,  bool busy,  String? lastProtectedPath)?  $default,) {final _that = this;
switch (_that) {
case _SessionState() when $default != null:
return $default(_that.status,_that.identity,_that.pendingEmail,_that.errorMessage,_that.busy,_that.lastProtectedPath);case _:
  return null;

}
}

}

/// @nodoc


class _SessionState implements SessionState {
  const _SessionState({this.status = AuthStatus.unknown, this.identity, this.pendingEmail, this.errorMessage, this.busy = false, this.lastProtectedPath});
  

@override@JsonKey() final  AuthStatus status;
@override final  ManagerIdentity? identity;
@override final  String? pendingEmail;
@override final  String? errorMessage;
@override@JsonKey() final  bool busy;
@override final  String? lastProtectedPath;

/// Create a copy of SessionState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SessionStateCopyWith<_SessionState> get copyWith => __$SessionStateCopyWithImpl<_SessionState>(this, _$identity);



@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _SessionState&&(identical(other.status, status) || other.status == status)&&(identical(other.identity, identity) || other.identity == identity)&&(identical(other.pendingEmail, pendingEmail) || other.pendingEmail == pendingEmail)&&(identical(other.errorMessage, errorMessage) || other.errorMessage == errorMessage)&&(identical(other.busy, busy) || other.busy == busy)&&(identical(other.lastProtectedPath, lastProtectedPath) || other.lastProtectedPath == lastProtectedPath));
}


@override
int get hashCode => Object.hash(runtimeType,status,identity,pendingEmail,errorMessage,busy,lastProtectedPath);

@override
String toString() {
  return 'SessionState(status: $status, identity: $identity, pendingEmail: $pendingEmail, errorMessage: $errorMessage, busy: $busy, lastProtectedPath: $lastProtectedPath)';
}


}

/// @nodoc
abstract mixin class _$SessionStateCopyWith<$Res> implements $SessionStateCopyWith<$Res> {
  factory _$SessionStateCopyWith(_SessionState value, $Res Function(_SessionState) _then) = __$SessionStateCopyWithImpl;
@override @useResult
$Res call({
 AuthStatus status, ManagerIdentity? identity, String? pendingEmail, String? errorMessage, bool busy, String? lastProtectedPath
});




}
/// @nodoc
class __$SessionStateCopyWithImpl<$Res>
    implements _$SessionStateCopyWith<$Res> {
  __$SessionStateCopyWithImpl(this._self, this._then);

  final _SessionState _self;
  final $Res Function(_SessionState) _then;

/// Create a copy of SessionState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? identity = freezed,Object? pendingEmail = freezed,Object? errorMessage = freezed,Object? busy = null,Object? lastProtectedPath = freezed,}) {
  return _then(_SessionState(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AuthStatus,identity: freezed == identity ? _self.identity : identity // ignore: cast_nullable_to_non_nullable
as ManagerIdentity?,pendingEmail: freezed == pendingEmail ? _self.pendingEmail : pendingEmail // ignore: cast_nullable_to_non_nullable
as String?,errorMessage: freezed == errorMessage ? _self.errorMessage : errorMessage // ignore: cast_nullable_to_non_nullable
as String?,busy: null == busy ? _self.busy : busy // ignore: cast_nullable_to_non_nullable
as bool,lastProtectedPath: freezed == lastProtectedPath ? _self.lastProtectedPath : lastProtectedPath // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
