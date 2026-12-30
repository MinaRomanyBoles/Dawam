import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:dawam/features/attendance/presentation/pages/outside_range_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_receipt_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'live_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> submitPunch(
    WidgetTester tester, {
    required Locale locale,
    required PunchAction action,
    required String code,
    required CountingLocationGateway location,
  }) async {
    final deps = await runLive(
      tester,
      () => liveDependencies(locationGateway: location),
    );
    await tester.pumpWidget(DawamApp(dependencies: deps, locale: locale));
    await tester.pump();
    await pumpUntil(
      tester,
      () => find.byType(PrimaryButton).evaluate().isNotEmpty,
    );
    await tester.tap(find.byType(PrimaryButton).first);
    await pumpUntil(tester, () => find.byType(PunchPage).evaluate().isNotEmpty);
    if (action == PunchAction.out) {
      await tester.tap(
        find.text(locale.languageCode == 'ar' ? 'انصراف' : 'Check out'),
      );
      await tester.pump();
    }
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), code);
    await tester.enterText(fields.at(1), liveSecret('ACC_EMPLOYEE_PIN'));
    final confirm = find
        .text(
          action == PunchAction.out
              ? (locale.languageCode == 'ar'
                    ? 'تأكيد الانصراف'
                    : 'Confirm check-out')
              : (locale.languageCode == 'ar'
                    ? 'تأكيد الحضور'
                    : 'Confirm check-in'),
        )
        .hitTestable();
    await tester.tap(confirm);
    final complete = find
        .text(
          action == PunchAction.out
              ? (locale.languageCode == 'ar'
                    ? 'إتمام الانصراف'
                    : 'Complete check-out')
              : (locale.languageCode == 'ar'
                    ? 'إتمام التسجيل'
                    : 'Complete check-in'),
        )
        .hitTestable();
    await pumpUntil(
      tester,
      () =>
          complete.evaluate().isNotEmpty ||
          find.byType(OutsideRangePage).evaluate().isNotEmpty ||
          find.byType(PunchReceiptPage).evaluate().isNotEmpty,
    );
    if (complete.evaluate().isNotEmpty) {
      await tester.tap(complete);
    }
  }

  testWidgets('live T14 IN location_outside opens S03 once in English', (
    tester,
  ) async {
    if (!liveConfigured()) {
      return;
    }
    final ids = loadLiveIds();
    final location = CountingLocationGateway(outsideReading());
    await submitPunch(
      tester,
      locale: const Locale('en'),
      action: PunchAction.inn,
      code: ids['empInCode'],
      location: location,
    );
    await pumpUntil(
      tester,
      () => find.byType(OutsideRangePage).evaluate().isNotEmpty,
    );
    expect(find.byType(OutsideRangePage), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(OutsideRangePage),
        matching: find.textContaining('30.044'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(OutsideRangePage),
        matching: find.textContaining('31.235'),
      ),
      findsNothing,
    );
    expect(location.reads, 1);
    expect(find.textContaining('m'), findsWidgets);
    final punchCount = await runLive(
      tester,
      () => psql(
        "SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids['empInCode']}';",
      ),
    );
    expect(punchCount, '0');
    final evidence = await runLive(
      tester,
      () => psql(
        "SELECT count(*) FROM public.location_evidence e JOIN public.punch_attempts a ON a.id = e.attempt_id JOIN public.employees emp ON emp.id = a.employee_id WHERE emp.employee_code = '${ids['empInCode']}' AND e.verdict = 'rejected';",
      ),
    );
    expect(int.parse(evidence), greaterThanOrEqualTo(1));
    final cooldown = await runLive(
      tester,
      () => psql(
        "SELECT private.last_success_at(e.company_id, e.id) IS NOT NULL FROM public.employees e WHERE e.employee_code = '${ids['empInCode']}';",
      ),
    );
    expect(cooldown, 'f');
    await finishLiveWidgetTest(tester);
  });

  testWidgets('live T14 IN location_outside opens S03 once in Arabic', (
    tester,
  ) async {
    if (!liveConfigured()) {
      return;
    }
    final ids = loadLiveIds();
    await submitPunch(
      tester,
      locale: const Locale('ar'),
      action: PunchAction.inn,
      code: ids['empInCode'],
      location: CountingLocationGateway(outsideReading()),
    );
    await pumpUntil(
      tester,
      () => find.byType(OutsideRangePage).evaluate().isNotEmpty,
    );
    expect(find.byType(OutsideRangePage), findsOneWidget);
    expect(find.text('خارج نطاق الفرع'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(OutsideRangePage),
        matching: find.textContaining('30.044'),
      ),
      findsNothing,
    );
    await finishLiveWidgetTest(tester);
  });

  testWidgets('live T14 OUT location_outside opens S03 once in English', (
    tester,
  ) async {
    if (!liveConfigured()) {
      return;
    }
    final ids = loadLiveIds();
    await submitPunch(
      tester,
      locale: const Locale('en'),
      action: PunchAction.out,
      code: ids['empOutCode'],
      location: CountingLocationGateway(outsideReading()),
    );
    await pumpUntil(
      tester,
      () => find.byType(OutsideRangePage).evaluate().isNotEmpty,
    );
    expect(find.byType(OutsideRangePage), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(OutsideRangePage),
        matching: find.textContaining('30.044'),
      ),
      findsNothing,
    );
    final outs = await runLive(
      tester,
      () => psql(
        "SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids['empOutCode']}' AND p.action = 'OUT';",
      ),
    );
    expect(outs, '0');
    await finishLiveWidgetTest(tester);
  });

  testWidgets('live T14 OUT location_outside opens S03 once in Arabic', (
    tester,
  ) async {
    if (!liveConfigured()) {
      return;
    }
    final ids = loadLiveIds();
    await submitPunch(
      tester,
      locale: const Locale('ar'),
      action: PunchAction.out,
      code: ids['empOutCode'],
      location: CountingLocationGateway(outsideReading()),
    );
    await pumpUntil(
      tester,
      () => find.byType(OutsideRangePage).evaluate().isNotEmpty,
    );
    expect(find.text('خارج نطاق الفرع'), findsOneWidget);
    await finishLiveWidgetTest(tester);
  });

  testWidgets(
    'live T14 retry from A04 uses a new request id and fresh evidence',
    (tester) async {
      if (!liveConfigured()) {
        return;
      }
      final ids = loadLiveIds();
      final location = CountingLocationGateway(outsideReading());
      try {
        await submitPunch(
          tester,
          locale: const Locale('en'),
          action: PunchAction.inn,
          code: ids['empInCode'],
          location: location,
        );
        await pumpUntil(
          tester,
          () => find.byType(OutsideRangePage).evaluate().isNotEmpty,
        );
        final bloc = tester
            .element(find.byType(OutsideRangePage))
            .read<PunchBloc>();
        final firstId = bloc.state.requestId;
        await tester.tap(find.text('Retry location'));
        await pumpUntil(
          tester,
          () =>
              find.byType(PunchPage).evaluate().length == 1 &&
              find.byType(OutsideRangePage).evaluate().isEmpty,
        );
        expect(bloc.state.requestId, isNot(firstId));
        expect(bloc.state.pin, isEmpty);
        await tester.enterText(find.byType(TextField).at(0), ids['empInCode']);
        await tester.enterText(
          find.byType(TextField).at(1),
          liveSecret('ACC_EMPLOYEE_PIN'),
        );
        await tester.tap(find.text('Confirm check-in').hitTestable());
        await pumpUntil(
          tester,
          () => find
              .text('Complete check-in')
              .hitTestable()
              .evaluate()
              .isNotEmpty,
        );
        await tester.tap(find.text('Complete check-in').hitTestable());
        await pumpUntil(tester, () => location.reads >= 2);
        await pumpUntil(
          tester,
          () => find.byType(OutsideRangePage).evaluate().isNotEmpty,
        );
        expect(location.reads, greaterThanOrEqualTo(2));
        expect(bloc.state.requestId, isNot(firstId));
      } finally {
        await finishLiveWidgetTest(tester);
      }
    },
  );

  testWidgets('live T14 disabled location checking skips capture', (
    tester,
  ) async {
    if (!liveConfigured()) {
      return;
    }
    final ids = loadLiveIds();
    final location = CountingLocationGateway(
      insideReading(),
      failIfCalled: true,
    );
    await submitPunch(
      tester,
      locale: const Locale('en'),
      action: PunchAction.inn,
      code: ids['empOpenCode'],
      location: location,
    );
    await pumpUntil(
      tester,
      () => find.byType(PunchReceiptPage).evaluate().isNotEmpty,
    );
    expect(find.byType(PunchReceiptPage), findsOneWidget);
    expect(location.reads, 0);
    expect(location.permissionChecks, 0);
    await finishLiveWidgetTest(tester);
  });
}
