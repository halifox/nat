import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/main.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    final dispatcher = TestWidgetsFlutterBinding.instance.platformDispatcher;
    dispatcher.localesTestValue = const [Locale('zh', 'CN')];
    addTearDown(dispatcher.clearLocalesTestValue);
  });

  testWidgets('desktop routes expose each tool', (tester) async {
    await tester.runAsync(DiagnosticHistory.instance.load);
    await tester.binding.setSurfaceSize(const Size(1250, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const NatTesterApp());
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);

    for (final (label, content) in [
      ('节点与稳定性', '采样配置'),
      ('UDP 大包测试', '报文大小阶梯'),
      ('历史与报告', '诊断记录'),
      ('双设备直连', '双设备测试'),
      ('UDP TURN 回环', 'UDP TURN 配置'),
      ('NAT 诊断', '高级参数'),
    ]) {
      final destination = switch (label) {
        '历史与报告' => '历史与报告',
        '双设备直连' => '联测',
        _ => '工具',
      };
      final rail = find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text(destination),
      );
      await tester.tap(rail);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (destination != '历史与报告') {
        final tool = find.descendant(
          of: find.byType(ListTile),
          matching: find.text(label == '双设备直连' ? '手工 UDP 直连' : label),
        );
        if (tool.evaluate().isEmpty) {
          await tester.tap(rail);
          await tester.pumpAndSettle();
        }
        await Scrollable.ensureVisible(tester.element(tool), alignment: 0.5);
        await tester.pumpAndSettle();
        expect(tool.hitTestable(), findsOneWidget);
        await tester.tap(tool.hitTestable());
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(content), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('mobile menu preserves form state across navigation and resize', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const NatTesterApp());
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('工具'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('UDP TURN 回环'));
    await tester.pump();
    await tester.tap(find.text('UDP TURN 回环'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'turn:local.example:3478',
    );
    await tester.tap(find.widgetWithText(NavigationDestination, '诊断'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '工具'));
    await tester.pumpAndSettle();
    expect(find.text('turn:local.example:3478'), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(1000, 720));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('turn:local.example:3478'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile NAT settings route edits the original form', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const NatTesterApp());
    await tester.pumpAndSettle();
    final natTool = find.text('NAT 诊断');
    await tester.ensureVisible(natTool);
    await tester.pumpAndSettle();
    await tester.tap(natTool);
    await tester.pumpAndSettle();
    final settings = find.text('高级参数');
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.text('NAT 高级参数'), findsOneWidget);
    final fingerprint = find.byType(Switch);
    await tester.ensureVisible(fingerprint);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(fingerprint).value, isTrue);
    await tester.tap(fingerprint);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(fingerprint).value, isFalse);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(fingerprint).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('imported reports display legacy result labels in Chinese', () {
    final record = DiagnosticRecord.fromJson({
      'title': 'NAT 诊断',
      'network': 'Wi-Fi',
      'time': '2026-01-01T00:00:00Z',
      'values': {
        'IPv4 可达性': '可达 (Reachable)',
        '映射存活时间': '1 小时 2 分钟 (1 h 2 min)',
        'OTHER-ADDRESS': '支持 (Supported)',
      },
    });

    expect(record.values, {
      'IPv4 可达性': '可达',
      '映射存活时间': '1 小时 2 分钟',
      'OTHER-ADDRESS': '支持',
    });
  });

  test(
    'reports survive reopening and export only the selected records',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nat-history-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final history = DiagnosticHistory(directory: directory);
      final time = DateTime.utc(2026, 1, 1);
      await Future.wait([
        history.add(
          DiagnosticRecord('NAT 诊断', 'Wi-Fi', time, {'reachable': true}),
        ),
        history.add(
          DiagnosticRecord('NAT 诊断', '热点', time, {'reachable': false}),
        ),
      ]);
      final reopened = DiagnosticHistory(directory: directory);
      await reopened.load();
      expect(reopened.records.map((record) => record.network), ['热点', 'Wi-Fi']);
      final file = await reopened.export([reopened.records.last]);
      final report = await file.readAsString();
      expect(report, contains('Wi-Fi'));
      expect(report, isNot(contains('热点')));
    },
  );
}
