import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/audit_event.dart';
import '../../domain/audit_filters.dart';
import '../../domain/audit_repository.dart';

class ActivityLogState {
  const ActivityLogState({
    this.events = const [],
    this.filters = const AuditFilters(),
    this.loading = true,
    this.loadingMore = false,
    this.hasMore = true,
    this.error,
  });

  final List<AuditEvent> events;
  final AuditFilters filters;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final Object? error;
}

class ActivityLogCubit extends Cubit<ActivityLogState> {
  ActivityLogCubit({required this.repository, required this.companyId})
    : super(const ActivityLogState());

  final AuditRepository repository;
  final String companyId;
  int _request = 0;

  Future<void> load() async {
    final request = ++_request;
    emit(ActivityLogState(filters: state.filters));
    try {
      final events = await repository.list(
        companyId: companyId,
        filters: state.filters,
      );
      if (isClosed || request != _request) return;
      emit(
        ActivityLogState(
          events: events,
          filters: state.filters,
          loading: false,
          hasMore: events.length == 30,
        ),
      );
    } catch (error) {
      if (isClosed || request != _request) return;
      emit(
        ActivityLogState(filters: state.filters, loading: false, error: error),
      );
    }
  }

  Future<void> setFilters(AuditFilters filters) async {
    emit(ActivityLogState(filters: filters));
    await load();
  }

  Future<void> clearFilters() => setFilters(const AuditFilters());

  Future<void> loadMore() async {
    if (state.loading ||
        state.loadingMore ||
        !state.hasMore ||
        state.events.isEmpty) {
      return;
    }
    final request = ++_request;
    final current = state;
    emit(
      ActivityLogState(
        events: current.events,
        filters: current.filters,
        loading: false,
        loadingMore: true,
        hasMore: current.hasMore,
      ),
    );
    try {
      final page = await repository.list(
        companyId: companyId,
        filters: current.filters,
        before: current.events.last,
      );
      if (isClosed || request != _request) return;
      emit(
        ActivityLogState(
          events: [...current.events, ...page],
          filters: current.filters,
          loading: false,
          hasMore: page.length == 30,
        ),
      );
    } catch (error) {
      if (isClosed || request != _request) return;
      emit(
        ActivityLogState(
          events: current.events,
          filters: current.filters,
          loading: false,
          hasMore: current.hasMore,
          error: error,
        ),
      );
    }
  }
}
