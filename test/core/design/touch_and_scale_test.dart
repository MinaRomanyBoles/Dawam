import 'package:dawam/core/design/aurora_theme.dart';
import 'package:dawam/core/design/aurora_tokens.dart';
import 'package:dawam/core/design/aurora_widgets.dart';
import 'package:dawam/core/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('primary button keeps 54px height at 200% text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAuroraTheme(const Locale('en')),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) {
          return MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          );
        },
        home: Scaffold(
          body: PrimaryButton(label: 'Save changes', onPressed: () {}),
        ),
      ),
    );
    final size = tester.getSize(find.byType(PrimaryButton));
    expect(size.height, greaterThanOrEqualTo(AuroraTokens.buttonHeight));
    expect(find.text('Save changes'), findsOneWidget);
  });

  testWidgets('codes stay LTR inside Arabic layout', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: LtrText('DW-1042 09:05'),
        ),
      ),
    );
    final direction = tester.widget<Directionality>(
      find.descendant(
        of: find.byType(LtrText),
        matching: find.byType(Directionality),
      ),
    );
    expect(direction.textDirection, TextDirection.ltr);
  });
}
