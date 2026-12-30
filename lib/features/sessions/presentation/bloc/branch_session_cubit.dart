import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/branch_session_repository.dart';
import '../../domain/session_models.dart';

class BranchSessionViewState {
  const BranchSessionViewState({
    this.snapshot,
    this.qrPayload,
    this.error,
    this.loading = true,
    this.busy = false,
  });

  final BranchSessionSnapshot? snapshot;
  final String? qrPayload;
  final Object? error;
  final bool loading;
  final bool busy;
}

class BranchSessionCubit extends Cubit<BranchSessionViewState> {
  BranchSessionCubit({
    required this.repository,
    required this.companyId,
    required this.branchId,
  }) : super(const BranchSessionViewState());

  final BranchSessionRepository repository;
  final String companyId;
  final String branchId;
  int _seq = 0;

  Future<void> load() async {
    final op = ++_seq;
    try {
      final snapshot = await repository.load(companyId, branchId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(BranchSessionViewState(snapshot: snapshot, loading: false));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(BranchSessionViewState(error: error, loading: false));
    }
  }

  Future<void> control({
    required String action,
    bool? continuous,
    bool? requiresQr,
    bool? requiresLocation,
    DateTime? until,
  }) async {
    emit(
      BranchSessionViewState(
        snapshot: state.snapshot,
        qrPayload: state.qrPayload,
        loading: false,
        busy: true,
      ),
    );
    try {
      final snapshot = await repository.control(
        companyId: companyId,
        branchId: branchId,
        action: action,
        continuous: continuous,
        requiresQr: requiresQr,
        requiresLocation: requiresLocation,
        until: until,
      );
      if (isClosed) {
        return;
      }
      emit(BranchSessionViewState(snapshot: snapshot, loading: false));
    } catch (error) {
      if (isClosed) {
        return;
      }
      emit(
        BranchSessionViewState(
          snapshot: state.snapshot,
          error: error,
          loading: false,
        ),
      );
    }
  }

  Future<void> issueQr() async {
    try {
      final payload = await repository.issueQr(companyId, branchId);
      if (isClosed) {
        return;
      }
      emit(
        BranchSessionViewState(
          snapshot: state.snapshot,
          qrPayload: payload,
          loading: false,
        ),
      );
    } catch (error) {
      if (isClosed) {
        return;
      }
      emit(
        BranchSessionViewState(
          snapshot: state.snapshot,
          error: error,
          loading: false,
        ),
      );
    }
  }

  Future<void> rotateQr() async {
    try {
      final payload = await repository.rotateQr(companyId, branchId);
      if (isClosed) {
        return;
      }
      emit(
        BranchSessionViewState(
          snapshot: state.snapshot,
          qrPayload: payload,
          loading: false,
        ),
      );
    } catch (error) {
      if (isClosed) {
        return;
      }
      emit(
        BranchSessionViewState(
          snapshot: state.snapshot,
          error: error,
          loading: false,
        ),
      );
    }
  }
}
