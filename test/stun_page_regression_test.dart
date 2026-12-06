import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/protocol/protocol_pages.dart';

void main() {
  testWidgets(
    'changing STUN validation output remains selectable static text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 1080));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: StunToolsPage())),
        );
        final field = find.byType(TextField).first;
        final start = find.text('开始查询');

        Future<void> runWithRetries(String value) async {
          final retries = find.byWidgetPredicate(
            (widget) =>
                widget is TextField &&
                widget.decoration?.labelText == 'UDP 重试次数',
          );
          await Scrollable.ensureVisible(
            tester.element(retries),
            alignment: 0.5,
          );
          await tester.pumpAndSettle();
          await tester.enterText(retries, value);
          await Scrollable.ensureVisible(tester.element(start), alignment: 0.5);
          await tester.pumpAndSettle();
          await tester.tap(start.hitTestable());
          await tester.pumpAndSettle();
        }

        await tester.enterText(field, 'stun:127.0.0.1');
        for (final retries in ['-1', '7']) {
          await runWithRetries(retries);
          final output = find.text('请输入有效的绑定地址、端口、超时和重试次数。');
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
