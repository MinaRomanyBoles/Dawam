import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/presentation/bloc/punch_bloc.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/unknown_outcome_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/attendance/scripted_punch.dart';
import '../support/fakes.dart';

void main() {
  testWidgets('unknown outcome stays on S05 in Arabic and English', (
    tester,
  ) async {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final repo = ScriptedPunchRepository(
        recordFailure: const AppFailure(
          FailureKind.unknownOutcome,
          'unknown',
          code: 'unknown_outcome',
        ),
        requiresLocation: false,
      );
      await tester.pumpWidget(
        DawamApp(
          key: ValueKey(locale.languageCode),
          dependencies: fakeDependencies(punchRepository: repo),
          locale: locale,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PrimaryButton).first);
      await tester.pumpAndSettle();
      expect(find.byType(PunchPage), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), '000001');
      await tester.enterText(find.byType(TextField).at(1), '123456');
      await tester.tap(
        find.text(
          locale.languageCode == 'ar' ? 'تأكيد الحضور' : 'Confirm check-in',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UnknownOutcomePage), findsOneWidget);
      expect(
        find.text(
          locale.languageCode == 'ar'
              ? 'لم نتأكد من التسجيل'
              : 'Unknown outcome',
        ),
        findsOneWidget,
      );
      final bloc = tester
          .element(find.byType(UnknownOutcomePage))
          .read<PunchBloc>();
      expect(bloc.state.requestId, isNotNull);
      expect(bloc.state.unresolved, isTrue);
      expect(bloc.state.pin, isEmpty);
      expect(bloc.state.employeeCode, isEmpty);

      await tester.tap(
        find.text(
          locale.languageCode == 'ar' ? 'العودة للبداية' : 'Back to home',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          locale.languageCode == 'ar'
              ? 'مغادرة هذه المحاولة؟'
              : 'Leave this attempt?',
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.text(
          locale.languageCode == 'ar'
              ? 'المغادرة مع الاحتفاظ بالاستعادة'
              : 'Leave and keep recovery',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UnknownOutcomePage), findsNothing);
      expect(bloc.state.recoveryParked, isTrue);
      expect(bloc.state.requestId, isNotNull);
      await tester.tap(
        find.text(
          locale.languageCode == 'ar'
              ? 'استئناف المحاولة السابقة'
              : 'Resume previous attempt',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UnknownOutcomePage), findsOneWidget);
    }
  });
}
