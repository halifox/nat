import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/main.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native diagnosis saves a report and copies its private summary', (
    tester,
  ) async {
    final address = InternetAddress.loopbackIPv4;
    final server = await RawDatagramSocket.bind(address, 0);
    final addressText = 'stun:${address.address}:${server.port}';
    final subscription = server.listen((event) {
      if (event != RawSocketEvent.read) return;
      while (true) {
        final datagram = server.receive();
        if (datagram == null) return;
        // Leave time to capture the running UI before sending the valid reply.
        Timer(const Duration(milliseconds: 1200), () {
          try {
            server.send(
              _bindingReply(datagram),
              datagram.address,
              datagram.port,
            );
          } on SocketException {
            // The test may have torn down the socket.
          }
        });
      }
    });
    addTearDown(() async {
      await subscription.cancel();
      server.close();
    });

    final preferences = AppPreferences.instance;
    await preferences.load();
    final originalTheme = preferences.theme;
    addTearDown(() => preferences.saveTheme(originalTheme));
    final originalLanguage = preferences.language;
    addTearDown(() => preferences.saveLanguage(originalLanguage));
    await preferences.saveLanguage(AppLanguage.simplifiedChinese);
    await preferences.saveTheme(ThemeMode.light);

    final boundary = GlobalKey();
    final frames = <String, String>{};
    binding.reportData = {'frames': frames};
    await tester.pumpWidget(
      RepaintBoundary(key: boundary, child: const NatTesterApp()),
    );
    await tester.pumpAndSettle();
    await _capture(frames, boundary, '01-diagnosis-home');

    final options = find.text('节点、地址族与预设');
    await tester.ensureVisible(options);
    await tester.pumpAndSettle();
    await tester.tap(options.hitTestable());
    await tester.pumpAndSettle();
    Finder fieldWith(String label) => find.widgetWithText(TextField, label);
    for (final (label, value) in [
      ('基础 STUN 节点', addressText),
      ('NAT 行为节点（留空仅查基础映射）', ''),
      ('网络备注（选填）', '验收 · 本机 UDP 夹具'),
    ]) {
      final field = fieldWith(label);
      expect(
        field,
        findsOneWidget,
        reason: 'Missing configuration field: $label',
      );
      await tester.ensureVisible(field);
      await tester.pump();
      await tester.enterText(field, value);
      await tester.pump();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final family = find.byType(DropdownButtonFormField<QuickFamily>);
    await tester.ensureVisible(family);
    await tester.tap(family);
    await tester.pumpAndSettle();
    await tester.tap(find.text(QuickFamily.ipv4.label).last);
    await tester.pumpAndSettle();
    final start = find.text('开始检测');
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pump();
    final stop = find.text('停止检测');
    for (var frame = 0; frame < 9; frame++) {
      if (stop.evaluate().isNotEmpty &&
          ModalRoute.of(tester.element(stop))?.animation?.isCompleted == true) {
        break;
      }
      await tester.pump(const Duration(milliseconds: 75));
    }
    expect(stop.hitTestable(), findsOneWidget);
    expect(ModalRoute.of(tester.element(stop))?.animation?.isCompleted, isTrue);
    await _capture(frames, boundary, '02-diagnosis-running');

    final open = find.text('查看完整报告');
    for (var attempt = 0; attempt < 30 && open.evaluate().isEmpty; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await tester.pump();
    }
    expect(open, findsOneWidget);
    expect(find.text('已收到 UDP 回复'), findsOneWidget);
    expect(find.text('检测部分完成'), findsOneWidget);
    final report = DiagnosticHistory.instance.records.firstWhere(
      (record) => record.network == '验收 · 本机 UDP 夹具',
    );
    expect(report.values['IPv4.mappedAddress'], startsWith('198.51.100.7:'));
    await _capture(frames, boundary, '03-diagnosis-finished');

    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('工单摘要'), findsOneWidget);
    final copy = find.text('复制去地址摘要');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('已复制去地址摘要'), findsOneWidget);
    expect(copy.hitTestable(), findsOneWidget);
    final copied = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    expect(copied, contains('IPv4 公网映射地址 已观察到'));
    expect(copied, isNot(contains('198.51.100.7')));
    expect(copied, isNot(contains('127.0.0.1')));
    expect(copied, isNot(contains('验收')));
    await _capture(frames, boundary, '04-report-shared');
    ScaffoldMessenger.of(tester.element(copy)).removeCurrentSnackBar();

    await preferences.saveTheme(ThemeMode.dark);
    await tester.pumpAndSettle();
    await _capture(frames, boundary, '05-report-dark');

    final toolNav = find.descendant(
      of: find.byType(NavigationRail).evaluate().isEmpty
          ? find.byType(NavigationBar)
          : find.byType(NavigationRail),
      matching: find.text('工具'),
    );
    await tester.tap(toolNav);
    await tester.pumpAndSettle();
    expect(find.text('诊断工具'), findsOneWidget);
    await _capture(frames, boundary, '06-tool-directory');
    expect(tester.takeException(), isNull);
  });
}

Future<void> _capture(
  Map<String, String> frames,
  GlobalKey key,
  String name,
) async {
  final render =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final frame = await render.toImage(pixelRatio: 1.5);
  try {
    final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
    final png = bytes!.buffer.asUint8List();
    frames[name] = base64Encode(png);
    if (const bool.fromEnvironment('NAT_UI_FRAME_FILES')) {
      final file = await File.fromUri(
        Directory.systemTemp.uri.resolve('nat-ui-evidence/$name.png'),
      ).create(recursive: true);
      await file.writeAsBytes(png, flush: true);
      debugPrint('NAT UI evidence: ${file.path}');
    }
  } finally {
    frame.dispose();
  }
}

Uint8List _bindingReply(Datagram datagram) {
  final response = Uint8List(32)..setRange(4, 20, datagram.data, 4);
  final header = ByteData.sublistView(response)
    ..setUint16(0, 0x0101)
    ..setUint16(2, 12)
    ..setUint16(20, 0x0020)
    ..setUint16(22, 8)
    ..setUint16(24, 1)
    ..setUint16(26, datagram.port ^ 0x2112);
  header.setUint32(28, 0xc6336407 ^ 0x2112a442);
  return response;
}
