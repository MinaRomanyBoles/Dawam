import 'package:dawam/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('app boots to welcome', (tester) async {
    await tester.pumpWidget(
      DawamApp(dependencies: fakeDependencies(), locale: const Locale('en')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Dawam'), findsOneWidget);
  });
}
