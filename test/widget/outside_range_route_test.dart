import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/domain/punch_models.dart';
import 'package:dawam/features/attendance/presentation/pages/outside_range_page.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/welcome_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/attendance/scripted_punch.dart';
import '../support/fakes.dart';

void main() {
  Future<ScriptedPunchRepository> rejectThroughUi(
    WidgetTester tester,
    Locale locale, {
    PunchAction action = PunchAction.inn,
    double? distanceM = 50.01,
    int? allowedRadiusM,
  }) async {
    final repo = ScriptedPunchRepository(
      recordFailure: AppFailure(
        FailureKind.validation,
        'location_outside',
        code: 'location_outside',
        distanceM: distanceM,
        allowedRadiusM: allowedRadiusM,
      ),
    );
    await tester.pumpWidget(
      DawamApp(
        dependencies: fakeDependencies(
          punchRepository: repo,
          locationGateway: ScriptedLocationGateway(),
        ),
        locale: locale,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PrimaryButton).first);
    await tester.pumpAndSettle();
    expect(find.byType(PunchPage), findsOneWidget);
    if (action == PunchAction.out) {
      await tester.tap(
        find.text(locale.languageCode == 'ar' ? 'انصراف' : 'Check out'),
      );
      await tester.pumpAndSettle();
    }
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '000001');
    await tester.enterText(fields.at(1), '123456');
    await tester.tap(
      find.text(
        action == PunchAction.out
            ? (locale.languageCode == 'ar'
                  ? 'تأكيد الانصراف'
                  : 'Confirm check-out')
            : (locale.languageCode == 'ar'
                  ? 'تأكيد الحضور'
                  : 'Confirm check-in'),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  for (final language in ['en', 'ar']) {
    final locale = Locale(language);
    final ar = language == 'ar';
    final distance = ar ? 'المسافة الحالية' : 'Current distance';
    final range = ar ? 'النطاق المسموح' : 'Allowed range';

    testWidgets('S03 accessible values ($language)', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await rejectThroughUi(tester, locale, allowedRadiusM: 37);
        final measured = tester.getSemantics(find.bySemanticsLabel(distance));
        final allowed = tester.getSemantics(find.bySemanticsLabel(range));
        expect(measured.value, ar ? '50.01 م' : '50.01 m');
        expect(allowed.value, ar ? '37 م' : '37 m');
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('S03 accessible fallbacks ($language)', (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await rejectThroughUi(tester, locale, distanceM: null);
        final measured = tester.getSemantics(find.bySemanticsLabel(distance));
        final allowed = tester.getSemantics(find.bySemanticsLabel(range));
        expect(
          measured.value,
          ar ? 'المسافة غير متاحة' : 'Distance unavailable',
        );
        expect(
          allowed.value,
          ar ? 'نطاق التحقق غير متاح' : 'Allowed radius unavailable',
        );
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('IN location_outside opens S03 in English once', (tester) async {
    await rejectThroughUi(tester, const Locale('en'));
    expect(find.byType(OutsideRangePage), findsOneWidget);
    expect(find.text('Outside branch range'), findsOneWidget);
    expect(find.text('50.01 m'), findsOneWidget);
    expect(find.textContaining('30.0444'), findsNothing);
    expect(find.textContaining('31.2357'), findsNothing);
  });

  testWidgets('IN location_outside opens S03 in Arabic once', (tester) async {
    await rejectThroughUi(tester, const Locale('ar'));
    expect(find.byType(OutsideRangePage), findsOneWidget);
    expect(find.text('خارج نطاق الفرع'), findsOneWidget);
    expect(find.textContaining('30.0444'), findsNothing);
  });

  testWidgets('OUT location_outside opens S03 in English once', (tester) async {
    await rejectThroughUi(tester, const Locale('en'), action: PunchAction.out);
    expect(find.byType(OutsideRangePage), findsOneWidget);
    expect(find.text('Outside branch range'), findsOneWidget);
  });

  testWidgets('OUT location_outside opens S03 in Arabic once', (tester) async {
    await rejectThroughUi(tester, const Locale('ar'), action: PunchAction.out);
    expect(find.byType(OutsideRangePage), findsOneWidget);
    expect(find.text('خارج نطاق الفرع'), findsOneWidget);
  });

  testWidgets(
    'missing distance uses a localized fallback without coordinates',
    (tester) async {
      await rejectThroughUi(tester, const Locale('en'), distanceM: null);
      expect(find.text('Distance unavailable'), findsOneWidget);
      expect(find.textContaining('30.0444'), findsNothing);
    },
  );

  testWidgets('S03 cancel returns home without a success receipt', (
    tester,
  ) async {
    await rejectThroughUi(tester, const Locale('en'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomePage), findsOneWidget);
    expect(find.byType(OutsideRangePage), findsNothing);
  });

  testWidgets('S03 retry reacquires location with a new request id', (
    tester,
  ) async {
    final repo = await rejectThroughUi(tester, const Locale('en'));
    final firstId = repo.recordedIds.single;
    repo.recordFailure = null;
    await tester.tap(find.text('Retry location'));
    await tester.pumpAndSettle();
    expect(repo.preparedIds, hasLength(2));
    expect(repo.preparedIds.last, isNot(firstId));
    expect(find.byType(OutsideRangePage), findsNothing);
  });
}
