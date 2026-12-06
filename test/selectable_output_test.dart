import 'support/test_localizations.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

void main() {
  testWidgets('updated diagnostic output stays selectable and read-only', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final value in ['第一次读取', '第二次读取']) {
        await tester.pumpWidget(
          MaterialApp(
            locale: testLocale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,

            home: Scaffold(
              body: Column(
                children: [SelectableOutput(value), DiagnosticError(value)],
              ),
            ),
          ),
        );
        expect(find.text(value), findsNWidgets(2));
        expect(find.byType(SelectionArea), findsNWidgets(2));
        expect(find.byType(EditableText), findsNothing);
      }
    } finally {
      semantics.dispose();
    }
  });
}
