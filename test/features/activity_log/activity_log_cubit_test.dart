import 'package:dawam/features/activity_log/domain/audit_event.dart';
import 'package:dawam/features/activity_log/domain/audit_filters.dart';
import 'package:dawam/features/activity_log/domain/audit_repository.dart';
import 'package:dawam/features/activity_log/presentation/bloc/activity_log_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

class _AuditRepository implements AuditRepository {
  final List<List<AuditEvent>> pages = [];
  AuditFilters? lastFilters;
  AuditEvent? lastCursor;
  Object? failure;

  @override
  Future<List<AuditEvent>> list({
    required String companyId,
    required AuditFilters filters,
    AuditEvent? before,
    int limit = 30,
  }) async {
    lastFilters = filters;
    lastCursor = before;
    if (failure != null) throw failure!;
    if (pages.isEmpty) return const [];
    return pages.removeAt(0);
  }
}

AuditEvent _event(int index) => AuditEvent(
  id: 'event-$index',
  actorId: 'manager-1',
  actorName: 'Manager',
  entityType: 'employee',
  entityKey: 'employee-$index',
  action: 'update',
  eventTime: DateTime.utc(2026, 12, 30, 10, index),
);

void main() {
  group('ActivityLogCubit', () {
    test('starts in a loading state', () async {
      final cubit = ActivityLogCubit(
        repository: _AuditRepository(),
        companyId: 'c1',
      );

      expect(cubit.state.loading, isTrue);
      await cubit.close();
    });

    test('represents an empty result without reporting more pages', () async {
      final cubit = ActivityLogCubit(
        repository: _AuditRepository(),
        companyId: 'c1',
      );

      await cubit.load();

      expect(cubit.state.events, isEmpty);
      expect(cubit.state.loading, isFalse);
      expect(cubit.state.hasMore, isFalse);
      await cubit.close();
    });

    test(
      'loads the first page and marks whether more records may exist',
      () async {
        final repository = _AuditRepository()
          ..pages.add(List.generate(30, _event));
        final cubit = ActivityLogCubit(repository: repository, companyId: 'c1');

        await cubit.load();

        expect(cubit.state.loading, isFalse);
        expect(cubit.state.events, hasLength(30));
        expect(cubit.state.hasMore, isTrue);
        await cubit.close();
      },
    );

    test('applies filters and resets the current page', () async {
      final filters = AuditFilters(
        search: 'Ahmed',
        actorId: 'manager-1',
        entityType: 'employee',
        action: 'update',
        from: DateTime.utc(2026, 12, 1),
        to: DateTime.utc(2026, 12, 31),
      );
      final repository = _AuditRepository()..pages.add([_event(1)]);
      final cubit = ActivityLogCubit(repository: repository, companyId: 'c1');

      await cubit.setFilters(filters);

      expect(repository.lastFilters?.search, 'Ahmed');
      expect(repository.lastFilters?.actorId, 'manager-1');
      expect(repository.lastFilters?.entityType, 'employee');
      expect(repository.lastFilters?.action, 'update');
      expect(repository.lastFilters?.from, DateTime.utc(2026, 12, 1));
      expect(repository.lastFilters?.to, DateTime.utc(2026, 12, 31));
      expect(cubit.state.events, hasLength(1));
      await cubit.close();
    });

    test(
      'loads the next page using the last event as a stable cursor',
      () async {
        final first = List.generate(30, _event);
        final second = [_event(30), _event(31)];
        final repository = _AuditRepository()
          ..pages.add(first)
          ..pages.add(second);
        final cubit = ActivityLogCubit(repository: repository, companyId: 'c1');

        await cubit.load();
        await cubit.loadMore();

        expect(cubit.state.events, hasLength(32));
        expect(repository.lastCursor?.id, 'event-29');
        expect(cubit.state.hasMore, isFalse);
        await cubit.close();
      },
    );

    test('exposes errors and can retry after a failed request', () async {
      final repository = _AuditRepository()..failure = StateError('offline');
      final cubit = ActivityLogCubit(repository: repository, companyId: 'c1');

      await cubit.load();
      expect(cubit.state.error, isNotNull);
      expect(cubit.state.loading, isFalse);

      repository
        ..failure = null
        ..pages.add([_event(1)]);
      await cubit.load();

      expect(cubit.state.error, isNull);
      expect(cubit.state.events, hasLength(1));
      await cubit.close();
    });

    test('clear filters restores an unfiltered query', () async {
      final repository = _AuditRepository()..pages.add([_event(1)]);
      final cubit = ActivityLogCubit(repository: repository, companyId: 'c1');
      await cubit.setFilters(const AuditFilters(search: 'test'));
      repository.pages.add([_event(2)]);

      await cubit.clearFilters();

      expect(cubit.state.filters.isEmpty, isTrue);
      expect(repository.lastFilters?.isEmpty, isTrue);
      await cubit.close();
    });
  });
}
