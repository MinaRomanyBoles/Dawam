import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/core/time/cairo_time.dart';
import 'package:dawam/features/auth/domain/session_models.dart';
import 'package:dawam/features/auth/presentation/bloc/session_bloc.dart';
import 'package:dawam/features/reviews/presentation/pages/correct_record_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';
import 'live_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> openReview(WidgetTester tester, String reviewId) async {
    final deps = await runLive(
      tester,
      () => liveDependencies(
        locationGateway: CountingLocationGateway(insideReading()),
      ),
    );
    await runLive(tester, () => signInManager(deps));
    final auth = FakeAuthRepository()
      ..user = ManagerIdentity(
        userId: deps.gateway.requireClient().auth.currentUser!.id,
        email: liveSecret('ACC_MANAGER_EMAIL'),
        emailConfirmed: true,
      );
    final wired = deps;
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(
          auth: auth,
          reviewRepository: wired.reviewRepository,
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pump();
    await pumpUntil(tester, () => find.byType(Navigator).evaluate().isNotEmpty);
    await unlockRestoredManager(tester);
    await pumpUntil(
      tester,
      () =>
          tester
              .element(find.byType(MaterialApp))
              .read<SessionBloc>()
              .state
              .status ==
          AuthStatus.authenticated,
    );
    final ids = loadLiveIds();
    GoRouter.of(
      tester.element(find.byType(Navigator)),
    ).go('/manager/${ids['companyId']}/reviews/$reviewId');
    await pumpUntil(
      tester,
      () => find.byType(CorrectRecordPage).evaluate().isNotEmpty,
    );
    await pumpUntil(
      tester,
      () => find.text('Save correction').evaluate().isNotEmpty,
    );
  }

  testWidgets(
    'live T19 M07 requires next-day date and persists Cairo 06:00',
    (tester) async {
      if (!liveConfigured()) {
        return;
      }
      final ids = loadLiveIds();
      await openReview(tester, ids['reviewHist']);
      expect(find.byType(DropdownButton<DateTime>), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), '06:00');
      await tester.enterText(find.byType(TextField).at(1), 'live missing exit');
      await tester.tap(find.text('Save correction'));
      await tester.pump();
      expect(
        find.text('Select the Cairo calendar date for this exit.'),
        findsWidgets,
      );
      final before = await runLive(
        tester,
        () => psql(
          "SELECT count(*) FROM public.punches WHERE shift_id = '${ids['shiftHist']}' AND action = 'OUT';",
        ),
      );
      expect(before, '0');

      await tester.ensureVisible(find.byType(DropdownButton<DateTime>));
      await tester.pump();
      await tester.tap(find.byType(DropdownButton<DateTime>));
      await tester.pump();
      await tester.tap(find.text('2026-04-01').last);
      await tester.pump();
      expect(find.text('2026-04-01'), findsWidgets);
      final save = find.widgetWithText(PrimaryButton, 'Save correction');
      await tester.ensureVisible(save);
      await tester.pump();
      await tester.tap(save);
      await pumpUntil(
        tester,
        () => find.byType(CorrectRecordPage).evaluate().isEmpty,
      );
      final utc = await runLive(
        tester,
        () => psql(
          "SELECT occurred_at AT TIME ZONE 'UTC' FROM public.punches WHERE shift_id = '${ids['shiftHist']}' AND action = 'OUT';",
        ),
      );
      expect(
        utc.startsWith('2026-04-01 04:00:00'),
        isTrue,
        reason: tester.allWidgets
            .whereType<Text>()
            .map((w) => w.data)
            .join(' | '),
      );
      final cairo = await runLive(
        tester,
        () => psql(
          "SELECT to_char(occurred_at AT TIME ZONE 'Africa/Cairo', 'YYYY-MM-DD HH24:MI') FROM public.punches WHERE shift_id = '${ids['shiftHist']}' AND action = 'OUT';",
        ),
      );
      expect(cairo, '2026-04-01 06:00');
      final recorded = await runLive(
        tester,
        () => psql(
          "SELECT recorded FROM public.operational_days WHERE shift_id = '${ids['shiftHist']}';",
        ),
      );
      expect(recorded, '28800000000');
      final workday = await runLive(
        tester,
        () => psql(
          "SELECT workday FROM public.operational_days WHERE shift_id = '${ids['shiftHist']}';",
        ),
      );
      expect(workday, '2026-03-31');
      await finishLiveWidgetTest(tester);
      await openReview(tester, ids['reviewHist']);
      expect(
        find.textContaining('06:00'),
        findsWidgets,
        reason: tester.allWidgets
            .whereType<Text>()
            .map((w) => w.data)
            .join(' | '),
      );
      await finishLiveWidgetTest(tester);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'live T20 repeated hour requires offset and gap writes nothing',
    (tester) async {
      if (!liveConfigured()) {
        return;
      }
      final ids = loadLiveIds();
      await openReview(tester, ids['reviewDst']);
      await tester.enterText(find.byType(TextField).at(1), 'dst choice');
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), '23:30');
      await tester.pump();
      expect(
        find.text(
          'This local time occurs twice. Choose the intended UTC offset.',
        ),
        findsWidgets,
      );
      await tester.tap(find.text('Save correction'));
      await tester.pump();
      final none = await runLive(
        tester,
        () => psql(
          "SELECT count(*) FROM public.punches WHERE shift_id = '${ids['shiftDst']}' AND action = 'OUT';",
        ),
      );
      expect(none, '0');

      final dstChoice = find.text('UTC+3 (daylight time)');
      await tester.ensureVisible(dstChoice);
      await tester.pump();
      await tester.tap(dstChoice);
      await tester.pump();
      final saveDst = find.widgetWithText(PrimaryButton, 'Save correction');
      await tester.ensureVisible(saveDst);
      await tester.pump();
      await tester.tap(saveDst);
      await pumpUntil(
        tester,
        () => find.byType(CorrectRecordPage).evaluate().isEmpty,
      );
      final dstUtc = await runLive(
        tester,
        () => psql(
          "SELECT occurred_at AT TIME ZONE 'UTC' FROM public.punches WHERE shift_id = '${ids['shiftDst']}' AND action = 'OUT';",
        ),
      );
      expect(dstUtc.startsWith('2026-10-29 20:30:00'), isTrue);

      await finishLiveWidgetTest(tester);
      await openReview(tester, ids['reviewGap']);
      await tester.ensureVisible(find.byType(DropdownButton<DateTime>));
      await tester.pump();
      await tester.tap(find.byType(DropdownButton<DateTime>));
      await tester.pump();
      await tester.tap(find.text('2026-04-24').last);
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), '00:30');
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(1), 'gap');
      await tester.pump();
      await tester.tap(find.text('Save correction'));
      await tester.pump();
      expect(
        find.text(
          'This local time does not exist on the selected date. Enter a valid Cairo time.',
        ),
        findsWidgets,
      );
      final gapOut = await runLive(
        tester,
        () => psql(
          "SELECT count(*) FROM public.punches WHERE shift_id = '${ids['shiftGap']}' AND action = 'OUT';",
        ),
      );
      expect(gapOut, '0');
      expect(CairoTime.formatHm(DateTime.utc(2026, 10, 29, 20, 30)), '23:30');
      await finishLiveWidgetTest(tester);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
