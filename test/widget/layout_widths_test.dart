import 'package:dawam/app/app.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/features/attendance/presentation/pages/punch_page.dart';
import 'package:dawam/features/attendance/presentation/pages/welcome_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets(
        'welcome and punch fit ${width.toInt()} ${locale.languageCode}',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            DawamApp(dependencies: fakeDependencies(), locale: locale),
          );
          await tester.pumpAndSettle();
          expect(find.byType(WelcomePage), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byType(PrimaryButton).first);
          await tester.pumpAndSettle();
          expect(find.byType(PunchPage), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets(
      'welcome and punch remain usable at 200% text ${locale.languageCode}',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          DawamApp(dependencies: fakeDependencies(), locale: locale),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.byType(PrimaryButton).first);
        await tester.tap(find.byType(PrimaryButton).first);
        await tester.pumpAndSettle();
        expect(find.byType(PunchPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
