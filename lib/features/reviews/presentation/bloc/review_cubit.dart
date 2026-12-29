import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/review_models.dart';
import '../../domain/review_repository.dart';

class ReviewState {
  const ReviewState({this.detail, this.error, this.loading = true});
  final ReviewDetail? detail;
  final Object? error;
  final bool loading;
}

class ReviewCubit extends Cubit<ReviewState> {
  ReviewCubit({required this.repository}) : super(const ReviewState());

  final ReviewRepository repository;
  int _seq = 0;

  Future<void> loadReview(String companyId, String reviewId) async {
    final op = ++_seq;
    emit(const ReviewState());
    try {
      final detail = await repository.load(companyId, reviewId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(ReviewState(detail: detail, loading: false));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(ReviewState(error: error, loading: false));
    }
  }

  Future<void> loadPunch(String companyId, String punchId) async {
    final op = ++_seq;
    emit(const ReviewState());
    try {
      final detail = await repository.loadPunch(companyId, punchId);
      if (isClosed || op != _seq) {
        return;
      }
      emit(ReviewState(detail: detail, loading: false));
    } catch (error) {
      if (isClosed || op != _seq) {
        return;
      }
      emit(ReviewState(error: error, loading: false));
    }
  }

  Future<void> resolve({
    required String companyId,
    required String reviewId,
    required Map<String, dynamic> decision,
    required String reason,
  }) {
    return repository.resolve(
      companyId: companyId,
      reviewId: reviewId,
      decision: decision,
      reason: reason,
    );
  }

  Future<void> addMovement({
    required String companyId,
    required String employeeId,
    required String action,
    required DateTime localDate,
    required String hm,
    Duration? chosenOffset,
    required String reason,
  }) {
    return repository.addMovement(
      companyId: companyId,
      employeeId: employeeId,
      action: action,
      localDate: localDate,
      hm: hm,
      chosenOffset: chosenOffset,
      reason: reason,
    );
  }

  Future<DateTime> amend({
    required String companyId,
    required String reviewId,
    required DateTime localDate,
    required String newExitHm,
    Duration? chosenOffset,
    required String reason,
    required int expectedVersion,
    required ReviewDetail preview,
    bool voided = false,
    String? action,
  }) {
    return repository.amend(
      companyId: companyId,
      reviewId: reviewId,
      localDate: localDate,
      newExitHm: newExitHm,
      chosenOffset: chosenOffset,
      reason: reason,
      expectedVersion: expectedVersion,
      preview: preview,
      voided: voided,
      action: action,
    );
  }
}
