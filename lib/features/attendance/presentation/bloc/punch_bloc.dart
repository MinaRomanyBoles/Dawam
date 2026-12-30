import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_failure.dart';
import '../../../../core/network/connectivity_monitor.dart';
import '../../domain/location_gateway.dart';
import '../../domain/punch_models.dart';
import '../../domain/punch_repository.dart';

sealed class PunchEvent {}

class PunchStarted extends PunchEvent {
  PunchStarted({this.action = PunchAction.inn, this.branchToken});
  final PunchAction action;
  final String? branchToken;
}

class PunchActionChanged extends PunchEvent {
  PunchActionChanged(this.action);
  final PunchAction action;
}

class PunchSubmitted extends PunchEvent {
  PunchSubmitted({required this.employeeCode, required this.pin});
  final String employeeCode;
  final String pin;
}

class PunchQrCaptured extends PunchEvent {
  PunchQrCaptured(this.token);
  final String token;
}

class PunchBranchLinkSelected extends PunchEvent {
  PunchBranchLinkSelected(this.token);
  final String token;
}

class PunchAttemptAbandoned extends PunchEvent {}

class PunchLocationConfirmed extends PunchEvent {}

class PunchRecoverRequested extends PunchEvent {
  PunchRecoverRequested({required this.employeeCode, required this.pin});
  final String employeeCode;
  final String pin;
}

class PunchRetryAfterRejection extends PunchEvent {}

class PunchMarkUnknown extends PunchEvent {}

class PunchUnknownParked extends PunchEvent {}

class PunchResumeRecovery extends PunchEvent {}

class PunchReset extends PunchEvent {}

enum PunchPhase {
  editing,
  preparing,
  needQr,
  needLocation,
  verifying,
  receipt,
  outside,
  unknown,
  error,
}

class PunchState {
  const PunchState({
    this.phase = PunchPhase.editing,
    this.action = PunchAction.inn,
    this.requestId,
    this.employeeCode = '',
    this.pin = '',
    this.branchToken,
    this.challenge,
    this.location,
    this.receipt,
    this.message,
    this.distanceM,
    this.allowedRadiusM,
    this.busy = false,
    this.requiresQr = false,
    this.requiresLocation = false,
    this.branchLinkNonce = 0,
    this.recoveryParked = false,
    this.recoveryRequestId,
    this.recoveryAction,
    this.retryAfterSeconds,
  });

  final PunchPhase phase;
  final PunchAction action;
  final String? requestId;
  final String employeeCode;
  final String pin;
  final String? branchToken;
  final String? challenge;
  final LocationReading? location;
  final PunchReceipt? receipt;
  final String? message;
  final double? distanceM;
  final int? allowedRadiusM;
  final bool busy;
  final bool requiresQr;
  final bool requiresLocation;
  final int branchLinkNonce;
  final bool recoveryParked;
  final String? recoveryRequestId;
  final PunchAction? recoveryAction;
  final int? retryAfterSeconds;

  bool get unresolved =>
      requestId != null &&
      ((phase == PunchPhase.unknown && !recoveryParked) ||
          phase == PunchPhase.verifying ||
          phase == PunchPhase.preparing);

  PunchState copyWith({
    PunchPhase? phase,
    PunchAction? action,
    String? requestId,
    String? employeeCode,
    String? pin,
    String? branchToken,
    String? challenge,
    LocationReading? location,
    PunchReceipt? receipt,
    String? message,
    double? distanceM,
    int? allowedRadiusM,
    bool? busy,
    bool? requiresQr,
    bool? requiresLocation,
    int? branchLinkNonce,
    bool? recoveryParked,
    String? recoveryRequestId,
    PunchAction? recoveryAction,
    int? retryAfterSeconds,
    bool clearReceipt = false,
    bool clearSecrets = false,
    bool clearChallenge = false,
    bool clearRadius = false,
    bool clearRecovery = false,
  }) {
    return PunchState(
      phase: phase ?? this.phase,
      action: action ?? this.action,
      requestId: requestId ?? this.requestId,
      employeeCode: clearSecrets ? '' : employeeCode ?? this.employeeCode,
      pin: clearSecrets ? '' : pin ?? this.pin,
      branchToken: clearSecrets ? null : branchToken ?? this.branchToken,
      challenge: (clearSecrets || clearChallenge)
          ? null
          : challenge ?? this.challenge,
      location: (clearSecrets || clearChallenge)
          ? null
          : location ?? this.location,
      receipt: clearReceipt ? null : receipt ?? this.receipt,
      message: message,
      distanceM: distanceM ?? this.distanceM,
      allowedRadiusM: clearRadius
          ? null
          : allowedRadiusM ?? this.allowedRadiusM,
      busy: busy ?? this.busy,
      requiresQr: requiresQr ?? this.requiresQr,
      requiresLocation: requiresLocation ?? this.requiresLocation,
      branchLinkNonce: branchLinkNonce ?? this.branchLinkNonce,
      recoveryParked: recoveryParked ?? this.recoveryParked,
      recoveryRequestId: clearRecovery
          ? null
          : recoveryRequestId ?? this.recoveryRequestId,
      recoveryAction: clearRecovery
          ? null
          : recoveryAction ?? this.recoveryAction,
      retryAfterSeconds: retryAfterSeconds ?? this.retryAfterSeconds,
    );
  }
}

class PunchBloc extends Bloc<PunchEvent, PunchState> {
  PunchBloc({
    required PunchRepository repository,
    required LocationGateway locationGateway,
    ConnectivityMonitor? connectivity,
  }) : _repository = repository, // ignore: prefer_initializing_formals
       _location = locationGateway, // ignore: prefer_initializing_formals
       _connectivity = connectivity, // ignore: prefer_initializing_formals
       super(const PunchState()) {
    on<PunchStarted>(_onStarted);
    on<PunchActionChanged>((event, emit) {
      if (state.unresolved) {
        return;
      }
      emit(state.copyWith(action: event.action));
    });
    on<PunchSubmitted>(_onSubmit);
    on<PunchQrCaptured>(_onQr);
    on<PunchBranchLinkSelected>(_onBranchLinkSelected);
    on<PunchAttemptAbandoned>(_onAttemptAbandoned);
    on<PunchLocationConfirmed>(_onLocation);
    on<PunchRecoverRequested>(_onRecover);
    on<PunchRetryAfterRejection>(_onRetryAfterRejection);
    on<PunchMarkUnknown>(_onMarkUnknown);
    on<PunchUnknownParked>(_onUnknownParked);
    on<PunchResumeRecovery>(_onResumeRecovery);
    on<PunchReset>(_onReset);
  }

  final PunchRepository _repository;
  final LocationGateway _location;
  final ConnectivityMonitor? _connectivity;

  Future<bool> _online() async {
    final monitor = _connectivity;
    if (monitor == null) {
      return true;
    }
    return monitor.isOnline();
  }

  void _onStarted(PunchStarted event, Emitter<PunchState> emit) {
    if (state.unresolved) {
      return;
    }
    emit(
      PunchState(
        action: event.action,
        branchToken: event.branchToken ?? state.branchToken,
        requestId: const Uuid().v4(),
        branchLinkNonce: state.branchLinkNonce,
        recoveryRequestId: state.recoveryRequestId,
        recoveryAction: state.recoveryAction,
        recoveryParked: state.recoveryRequestId != null,
      ),
    );
  }

  Future<void> _onSubmit(PunchSubmitted event, Emitter<PunchState> emit) async {
    if (state.busy || state.unresolved) {
      return;
    }
    if (!await _online()) {
      emit(
        state.copyWith(
          busy: false,
          phase: PunchPhase.error,
          message: 'offline',
        ),
      );
      return;
    }
    final requestId =
        (state.phase == PunchPhase.error || state.phase == PunchPhase.outside)
        ? const Uuid().v4()
        : (state.requestId ?? const Uuid().v4());
    emit(
      state.copyWith(
        busy: true,
        phase: PunchPhase.preparing,
        requestId: requestId,
        employeeCode: event.employeeCode,
        pin: event.pin,
        message: null,
      ),
    );
    try {
      final prepared = await _repository.prepare(
        requestId: requestId,
        employeeCode: event.employeeCode,
        pin: event.pin,
        action: state.action,
        branchToken: state.branchToken,
      );
      if (prepared.existingReceipt != null) {
        emit(
          state.copyWith(
            busy: false,
            phase: PunchPhase.receipt,
            receipt: prepared.existingReceipt,
            clearSecrets: true,
          ),
        );
        return;
      }
      await _continueAfterPrepare(emit, prepared);
    } on AppFailure catch (failure) {
      if (failure.code == 'qr_required') {
        emit(
          state.copyWith(
            busy: false,
            phase: PunchPhase.needQr,
            requiresQr: true,
            message: failure.code,
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          busy: false,
          phase: failure.isUnknownOutcome
              ? PunchPhase.unknown
              : PunchPhase.error,
          message: failure.code ?? failure.message,
          retryAfterSeconds: failure.retryAfterSeconds,
          clearSecrets: true,
          recoveryRequestId: failure.isUnknownOutcome
              ? state.requestId
              : state.recoveryRequestId,
          recoveryAction: failure.isUnknownOutcome
              ? state.action
              : state.recoveryAction,
          recoveryParked: false,
        ),
      );
    }
  }

  Future<void> _continueAfterPrepare(
    Emitter<PunchState> emit,
    PreparePunchResult prepared,
  ) async {
    final tokenMissing =
        state.branchToken == null || state.branchToken!.isEmpty;
    emit(
      state.copyWith(
        challenge: prepared.challenge,
        busy: false,
        requiresQr: prepared.requiresQr,
        requiresLocation: prepared.requiresLocation,
        allowedRadiusM: prepared.allowedRadiusM,
        clearRadius: prepared.allowedRadiusM == null,
        phase: prepared.requiresQr && tokenMissing
            ? PunchPhase.needQr
            : prepared.requiresLocation && state.location == null
            ? PunchPhase.needLocation
            : PunchPhase.verifying,
      ),
    );
    if (prepared.requiresQr && tokenMissing) {
      return;
    }
    if (prepared.requiresLocation && state.location == null) {
      return;
    }
    await _record(emit);
  }

  void _onBranchLinkSelected(
    PunchBranchLinkSelected event,
    Emitter<PunchState> emit,
  ) {
    if (state.unresolved) {
      return;
    }
    final token = event.token.trim();
    if (token.isEmpty) {
      return;
    }
    emit(
      PunchState(
        phase: PunchPhase.editing,
        action: state.action,
        branchToken: token,
        requestId: const Uuid().v4(),
        branchLinkNonce: state.branchLinkNonce + 1,
      ),
    );
  }

  void _onAttemptAbandoned(
    PunchAttemptAbandoned event,
    Emitter<PunchState> emit,
  ) {
    if (state.unresolved) {
      return;
    }
    emit(PunchState(branchLinkNonce: state.branchLinkNonce));
  }

  Future<void> _onQr(PunchQrCaptured event, Emitter<PunchState> emit) async {
    if (state.unresolved) {
      return;
    }
    if (state.phase != PunchPhase.needQr) {
      emit(
        PunchState(
          phase: PunchPhase.editing,
          action: state.action,
          branchToken: event.token,
          requestId: const Uuid().v4(),
          branchLinkNonce: state.branchLinkNonce,
        ),
      );
      return;
    }
    emit(state.copyWith(branchToken: event.token));
    if (state.challenge == null) {
      if (state.employeeCode.isEmpty || state.pin.isEmpty) {
        emit(state.copyWith(phase: PunchPhase.editing));
        return;
      }
      await _onSubmit(
        PunchSubmitted(employeeCode: state.employeeCode, pin: state.pin),
        emit,
      );
      return;
    }
    if (state.requiresLocation && state.location == null) {
      emit(state.copyWith(phase: PunchPhase.needLocation));
      return;
    }
    await _record(emit);
  }

  bool get _qrMissing =>
      state.requiresQr &&
      (state.branchToken == null || state.branchToken!.isEmpty);

  Future<void> _onLocation(
    PunchLocationConfirmed event,
    Emitter<PunchState> emit,
  ) async {
    if (_qrMissing) {
      emit(state.copyWith(busy: false, phase: PunchPhase.needQr));
      return;
    }
    emit(state.copyWith(busy: true, phase: PunchPhase.needLocation));
    try {
      final allowed = await _location.ensurePermission();
      if (!allowed) {
        emit(
          state.copyWith(
            busy: false,
            phase: PunchPhase.error,
            message: 'location_denied',
          ),
        );
        return;
      }
      final reading = await _location.readOnce();
      emit(
        state.copyWith(
          location: reading,
          busy: false,
          phase: PunchPhase.verifying,
        ),
      );
      await _record(emit);
    } on AppFailure catch (failure) {
      emit(
        state.copyWith(
          busy: false,
          phase: PunchPhase.error,
          message: failure.code ?? failure.message,
        ),
      );
    }
  }

  Future<void> _record(Emitter<PunchState> emit) async {
    final challenge = state.challenge;
    final requestId = state.requestId;
    if (_qrMissing) {
      emit(state.copyWith(busy: false, phase: PunchPhase.needQr));
      return;
    }
    if (challenge == null || requestId == null) {
      emit(
        state.copyWith(phase: PunchPhase.error, message: 'missing_challenge'),
      );
      return;
    }
    emit(state.copyWith(busy: true, phase: PunchPhase.verifying));
    try {
      final receipt = await _repository.record(
        requestId: requestId,
        challenge: challenge,
        branchToken: state.branchToken,
        location: state.location,
      );
      emit(
        state.copyWith(
          busy: false,
          phase: PunchPhase.receipt,
          receipt: receipt,
          clearSecrets: true,
          clearRecovery: true,
        ),
      );
    } on AppFailure catch (failure) {
      if (failure.code == 'location_outside' ||
          failure.code == 'outside_range') {
        emit(
          state.copyWith(
            busy: false,
            phase: PunchPhase.outside,
            message: 'location_outside',
            distanceM: failure.distanceM,
            allowedRadiusM: failure.allowedRadiusM ?? state.allowedRadiusM,
            clearSecrets: true,
          ),
        );
        return;
      }
      if (failure.code == 'policy_changed') {
        // Obsolete challenge: refresh effective policy radius, drop stale
        // challenge/location, and require an explicit fresh attempt.
        emit(
          state.copyWith(
            busy: false,
            phase: PunchPhase.error,
            message: 'policy_changed',
            allowedRadiusM: failure.allowedRadiusM,
            clearRadius: failure.allowedRadiusM == null,
            clearChallenge: true,
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          busy: false,
          phase: failure.isUnknownOutcome
              ? PunchPhase.unknown
              : PunchPhase.error,
          message: failure.code ?? failure.message,
          retryAfterSeconds: failure.retryAfterSeconds,
          clearSecrets: true,
          recoveryRequestId: failure.isUnknownOutcome ? requestId : null,
          recoveryAction: failure.isUnknownOutcome ? state.action : null,
          recoveryParked: false,
        ),
      );
    }
  }

  Future<void> _onRetryAfterRejection(
    PunchRetryAfterRejection event,
    Emitter<PunchState> emit,
  ) async {
    emit(
      PunchState(
        action: state.action,
        requestId: const Uuid().v4(),
        recoveryRequestId: state.recoveryRequestId,
        recoveryAction: state.recoveryAction,
        recoveryParked: state.recoveryParked,
      ),
    );
  }

  Future<void> _onRecover(
    PunchRecoverRequested event,
    Emitter<PunchState> emit,
  ) async {
    final requestId = state.recoveryRequestId ?? state.requestId;
    if (requestId == null) {
      emit(
        state.copyWith(phase: PunchPhase.unknown, message: 'manager_review'),
      );
      return;
    }
    if (state.busy) {
      return;
    }
    if (event.employeeCode.isEmpty || event.pin.isEmpty) {
      emit(state.copyWith(busy: false, phase: PunchPhase.unknown));
      return;
    }
    if (!await _online()) {
      emit(state.copyWith(busy: false, phase: PunchPhase.unknown));
      return;
    }
    emit(
      state.copyWith(
        busy: true,
        phase: PunchPhase.unknown,
        employeeCode: event.employeeCode,
        pin: event.pin,
      ),
    );
    try {
      final receipt = await _repository.recover(
        requestId: requestId,
        employeeCode: state.employeeCode,
        pin: state.pin,
        action: state.action,
      );
      if (receipt != null) {
        emit(
          state.copyWith(
            busy: false,
            phase: PunchPhase.receipt,
            receipt: receipt,
            clearSecrets: true,
            clearRecovery: true,
          ),
        );
        return;
      }
      await _completeUnresolved(emit, requestId);
    } on AppFailure catch (failure) {
      if (failure.code == 'location_outside' ||
          failure.code == 'outside_range') {
        emit(
          state.copyWith(
            busy: false,
            phase: PunchPhase.outside,
            message: 'location_outside',
            distanceM: failure.distanceM,
            allowedRadiusM: failure.allowedRadiusM ?? state.allowedRadiusM,
            clearSecrets: true,
          ),
        );
        return;
      }
      if (failure.isUnknownOutcome) {
        emit(
          state.copyWith(
            busy: false,
            phase: PunchPhase.unknown,
            message: failure.message,
            clearSecrets: true,
          ),
        );
        return;
      }
      emit(
        state.copyWith(
          busy: false,
          phase: PunchPhase.unknown,
          message: failure.code ?? failure.message,
          clearSecrets: true,
        ),
      );
    }
  }

  Future<void> _completeUnresolved(
    Emitter<PunchState> emit,
    String requestId,
  ) async {
    final prepared = await _repository.prepare(
      requestId: requestId,
      employeeCode: state.employeeCode,
      pin: state.pin,
      action: state.action,
      branchToken: state.branchToken,
    );
    if (prepared.existingReceipt != null) {
      emit(
        state.copyWith(
          busy: false,
          phase: PunchPhase.receipt,
          receipt: prepared.existingReceipt,
          clearSecrets: true,
          clearRecovery: true,
        ),
      );
      return;
    }
    if (prepared.allowedRadiusM != null) {
      emit(state.copyWith(allowedRadiusM: prepared.allowedRadiusM));
    }
    var location = state.location;
    if (prepared.requiresLocation) {
      final age = location == null
          ? 999
          : DateTime.now()
                .toUtc()
                .difference(location.measuredAt.toUtc())
                .inSeconds;
      if (location == null || age > 60) {
        final allowed = await _location.ensurePermission();
        if (!allowed) {
          emit(
            state.copyWith(
              busy: false,
              phase: PunchPhase.unknown,
              message: 'location_denied',
              clearSecrets: true,
            ),
          );
          return;
        }
        location = await _location.readOnce();
      }
    }
    if (prepared.requiresQr &&
        (state.branchToken == null || state.branchToken!.isEmpty)) {
      emit(state.copyWith(busy: false, phase: PunchPhase.needQr));
      return;
    }
    final challenge = prepared.challenge ?? state.challenge;
    if (challenge == null) {
      emit(state.copyWith(busy: false, phase: PunchPhase.unknown));
      return;
    }
    final receipt = await _repository.record(
      requestId: requestId,
      challenge: challenge,
      branchToken: state.branchToken,
      location: location,
    );
    emit(
      state.copyWith(
        busy: false,
        phase: PunchPhase.receipt,
        receipt: receipt,
        location: location,
        clearSecrets: true,
        clearRecovery: true,
      ),
    );
  }

  void _onMarkUnknown(PunchMarkUnknown event, Emitter<PunchState> emit) {
    if (state.requestId == null) {
      return;
    }
    emit(
      state.copyWith(
        busy: false,
        phase: PunchPhase.unknown,
        clearSecrets: true,
        recoveryRequestId: state.requestId,
        recoveryAction: state.action,
        recoveryParked: false,
      ),
    );
  }

  void _onUnknownParked(PunchUnknownParked event, Emitter<PunchState> emit) {
    if (state.phase != PunchPhase.unknown && state.recoveryRequestId == null) {
      return;
    }
    emit(
      state.copyWith(
        recoveryParked: true,
        recoveryRequestId: state.recoveryRequestId ?? state.requestId,
        recoveryAction: state.recoveryAction ?? state.action,
        clearSecrets: true,
        busy: false,
      ),
    );
  }

  void _onResumeRecovery(PunchResumeRecovery event, Emitter<PunchState> emit) {
    final requestId = state.recoveryRequestId;
    if (requestId == null) {
      return;
    }
    emit(
      state.copyWith(
        phase: PunchPhase.unknown,
        requestId: requestId,
        action: state.recoveryAction ?? state.action,
        recoveryParked: false,
        clearSecrets: true,
        busy: false,
      ),
    );
  }

  void _onReset(PunchReset event, Emitter<PunchState> emit) {
    emit(
      PunchState(
        recoveryRequestId: state.recoveryRequestId,
        recoveryAction: state.recoveryAction,
        recoveryParked: state.recoveryRequestId != null,
      ),
    );
  }
}
