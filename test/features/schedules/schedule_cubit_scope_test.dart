import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/schedules/domain/schedule_models.dart';
import 'package:dawam/features/schedules/presentation/bloc/schedule_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

void main() {
  test('empty employee id cannot save a broader schedule', () async {
    final cubit = ScheduleCubit(
      repository: EmptyScheduleRepository(),
      companyId: 'c1',
    );
    expect(
      () => cubit.saveSchedule(
        startHm: '09:00',
        endHm: '17:00',
        effectiveOn: DateTime(2026, 4, 1),
        employeeId: '',
      ),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.code,
          'code',
          'employee_required',
        ),
      ),
    );
    expect(
      () => cubit.saveSchedulesBulk(
        employeeIds: const [],
        startHm: '09:00',
        endHm: '17:00',
        effectiveOn: DateTime(2026, 4, 1),
      ),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.code,
          'code',
          'employee_required',
        ),
      ),
    );
    expect(
      () => cubit.saveException(
        exception: ScheduleException(
          employeeName: '',
          kind: 'shift',
          from: DateTime(2026, 4, 2),
          to: DateTime(2026, 4, 2),
          employeeId: '',
        ),
        resolveConflict: false,
      ),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.code,
          'code',
          'employee_required',
        ),
      ),
    );
    expect(
      () => cubit.saveExceptionsBulk(
        employeeIds: const [],
        exception: ScheduleException(
          employeeName: '',
          kind: 'shift',
          from: DateTime(2026, 4, 2),
          to: DateTime(2026, 4, 2),
        ),
        resolveConflict: false,
      ),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.code,
          'code',
          'employee_required',
        ),
      ),
    );
    await cubit.close();
  });
}
