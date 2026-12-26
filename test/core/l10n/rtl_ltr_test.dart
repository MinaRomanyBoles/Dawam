import 'package:dawam/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

void main() {
  testWidgets('Arabic welcome uses RTL', (tester) async {
    await tester.pumpWidget(
      DawamApp(dependencies: fakeDependencies(), locale: const Locale('ar')),
    );
    await tester.pumpAndSettle();
    expect(find.text('أهلاً بك في دوام'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('أهلاً بك في دوام'))),
      TextDirection.rtl,
    );
  });

  testWidgets('English welcome uses LTR', (tester) async {
    await tester.pumpWidget(
      DawamApp(dependencies: fakeDependencies(), locale: const Locale('en')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Dawam'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Welcome to Dawam'))),
      TextDirection.ltr,
    );
  });
}
