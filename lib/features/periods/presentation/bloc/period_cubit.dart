import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/period_models.dart';
import '../../domain/period_repository.dart';

class PeriodState {
  const PeriodState({
    this.checks = const [],
    this.closed,
    this.error,
    this.loading = true,
    this.busy = false,
  });

  final List<PeriodCheck> checks;
  final ClosedMonthSummary? closed;
  final Object? error;
  final bool loading;
  final bool busy;
}

class PeriodCubit extends Cubit<PeriodState> {
  PeriodCubit({required this.repository, required this.companyId})
    : super(const PeriodState());

  final PeriodRepository repository;
  final String companyId;
  int _seq = 0;

  Future<void> check(String month) async {
    final op = ++_seq;
    try {
      final checks = await repository.check(companyId, month);
      if (isClosed || op != _seq) {
        return;
      }
      emit(PeriodState(checks: checks, loading: false));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(PeriodState(error: error, loading: false));
    }
  }

  Future<ClosedMonthSummary?> loadClosed({
    required String branchId,
    required String month,
  }) async {
    final op = ++_seq;
    try {
      final closed = await repository.closedRecord(
        companyId: companyId,
        branchId: branchId,
        month: month,
      );
      if (isClosed || op != _seq) {
        return closed;
      }
      emit(PeriodState(closed: closed, loading: false));
      return closed;
    } catch (error) {
      if (isClosed || op != _seq) {
        return null;
      }
      emit(PeriodState(error: error, loading: false));
      return null;
    }
  }

  Future<void> closeMonth({
    required String branchId,
    required String month,
    required int previewVersion,
  }) {
    return repository.close(
      companyId: companyId,
      branchId: branchId,
      month: month,
      previewVersion: previewVersion,
    );
  }

  Future<void> reopen({
    required String branchId,
    required String month,
    required String closureId,
    required int expectedRevision,
    required String reason,
  }) {
    return repository.reopen(
      companyId: companyId,
      branchId: branchId,
      month: month,
      closureId: closureId,
      expectedRevision: expectedRevision,
      reason: reason,
    );
  }
}
