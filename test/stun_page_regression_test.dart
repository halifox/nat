import 'support/test_localizations.dart';

import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/protocol/stun_loopback.dart';
import 'package:nat_tester/protocol/stun_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/protocol/protocol_pages.dart';

void main() {
  test('real UDP loopback evidence renders in both languages', () async {
    final evidence = await runStunLoopback(const StunBindingClient());
    final chinese = localizeDiagnosticText(
      lookupAppLocalizations(const Locale('zh', 'CN')),
      evidence,
    );
    final english = localizeDiagnosticText(
      lookupAppLocalizations(const Locale('en')),
      evidence,
    );
    expect(chinese, contains('回环自检通过'));
    expect(chinese, contains('事务 ID'));
    expect(english, contains('Loopback self-test passed'));
    expect(english, contains('Transaction ID'));
    for (final text in [chinese, english]) {
      expect(text, contains('XOR-MAPPED-ADDRESS'));
      expect(text, isNot(contains('diagnostic.')));
    }
  });

  for (final locale in const [Locale('zh', 'CN'), Locale('en')]) {
    final l10n = lookupAppLocalizations(locale);

    testWidgets(
      'changing STUN validation output remains selectable in $locale',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1100, 1080));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final semantics = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              supportedLocales: testSupportedLocales,
              localizationsDelegates: testLocalizationsDelegates,
              home: const Scaffold(body: StunToolsPage()),
            ),
          );
          final field = find.byType(TextField).first;
          final start = find.text(l10n.startQuery);

          Future<void> runWithRetries(String value) async {
            final retries = find.byWidgetPredicate(
              (widget) =>
                  widget is TextField &&
                  widget.decoration?.labelText == l10n.udpRetries,
            );
            await Scrollable.ensureVisible(
              tester.element(retries),
              alignment: 0.5,
            );
            await tester.pumpAndSettle();
            await tester.enterText(retries, value);
            await Scrollable.ensureVisible(
              tester.element(start),
              alignment: 0.5,
            );
            await tester.pumpAndSettle();
            await tester.tap(start.hitTestable());
            await tester.pumpAndSettle();
          }

          await tester.enterText(field, 'stun:127.0.0.1');
          for (final retries in ['-1', '7']) {
            await runWithRetries(retries);
            final output = find.text(l10n.invalidBindingSettings);
            expect(output, findsOneWidget);
            expect(
              find.ancestor(of: output, matching: find.byType(SelectionArea)),
              findsOneWidget,
            );
            expect(find.byType(SelectableText), findsNothing);
          }
        } finally {
          semantics.dispose();
        }
      },
    );
  }
}
