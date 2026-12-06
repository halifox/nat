import 'dart:io';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/app_router.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';

const _paths = [
  '/',
  '/network',
  '/diagnostics/run/example',
  '/tools',
  '/tools/quick',
  '/tools/stun',
  '/tools/stun/capabilities',
  '/tools/network',
  '/tools/paths/dual-stack',
  '/tools/udp',
  '/tools/sampling',
  '/tools/udp-size',
  '/tools/nat',
  '/tools/nat/topology',
  '/tools/nat/port-allocation',
  '/tools/nat/lifetime',
  '/tools/nat/hairpin',
  '/tools/nat/port-mapping',
  '/tools/turn',
  '/tools/turn/transports',
  '/tools/turn/lifecycle',
  '/tools/turn/loopback',
  '/tools/protocol',
  '/tools/protocol/inspect',
  '/tools/protocol/request',
  '/tools/protocol/self-test',
  '/sessions',
  '/sessions/new',
  '/sessions/join',
  '/sessions/direct',
  '/sessions/echo',
  '/sessions/inbound',
  '/sessions/example',
  '/reports',
  '/reports/compare',
  '/reports/import',
  '/reports/example',
  '/settings',
  '/settings/servers',
  '/settings/permissions',
  '/settings/presets',
];

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      (binding as TestDefaultBinaryMessengerBinding).defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  late Directory temporary;

  setUpAll(() async {
    temporary = await Directory.systemTemp.createTemp('nat-layout-test-');
    messenger.setMockMethodCallHandler(paths, (_) async => temporary.path);
  });
  tearDownAll(() async {
    messenger.setMockMethodCallHandler(paths, null);
    await temporary.delete(recursive: true);
  });

  for (final (width, height, scale, brightness) in [
    (360.0, 780.0, 1.0, Brightness.light),
    (844.0, 390.0, 1.0, Brightness.light),
    (690.0, 720.0, 1.0, Brightness.light),
    (1080.0, 780.0, 1.0, Brightness.light),
    (1536.0, 900.0, 1.0, Brightness.dark),
    (390.0, 800.0, 2.0, Brightness.dark),
  ]) {
    testWidgets(
      'renders ${_paths.length} routes at ${width}x$height, text ×$scale, ${brightness.name}',
      (tester) async {
        await tester.runAsync(() async {
          await DiagnosticHistory.instance.load();
          await AppPreferences.instance.load();
        });
        tester.view.physicalSize = Size(width, height);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = createAppRouter();
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: scale > 1,
              ),
              child: child!,
            ),
          ),
        );
        for (final path in _paths) {
          router.go(path);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 450));
          await tester.pump();
          expect(router.routeInformationProvider.value.uri.path, path);
          expect(
            find.byType(width < 780 ? NavigationBar : NavigationRail),
            findsOneWidget,
          );
          expect(find.text('页面无法打开'), findsNothing, reason: path);
          expect(tester.takeException(), isNull, reason: path);
        }
      },
    );
  }

  testWidgets('large text report wraps IPv6 and long selectable evidence', (
    tester,
  ) async {
    final address = '[2001:db8:1234:5678:9abc:def0:1234:5678]:54321';
    final log = List.filled(45, 'STUN Binding $address · received').join('\n');
    final record = DiagnosticRecord('一键检测', '脱敏的 IPv6 记录', DateTime.utc(2026), {
      '运行状态': '部分完成',
      'IPv6 公网映射': address,
      'IPv6 UDP 对照': '行为节点已回复',
      'IPv6 分类状态': '节点不支持',
      '执行记录': log,
    });
    await tester.runAsync(() => DiagnosticHistory.instance.add(record));
    tester.view.physicalSize = const Size(390, 810);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = createAppRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
      ),
    );
    router.go('/reports/${record.id}');
    for (var frame = 0; frame < 6; frame++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('节点能力有限'), findsOneWidget);
    expect(find.text('已收到 UDP 回复'), findsOneWidget);
    expect(find.text('复制去地址摘要').hitTestable(), findsOneWidget);
    final evidence = find.text('完整诊断证据');
    await tester.dragUntilVisible(
      evidence.hitTestable(),
      find.byType(ListView).first,
      const Offset(0, -250),
    );
    await tester.tap(evidence.hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(SelectionArea), findsWidgets);
    expect(find.textContaining(address), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion exposes a semantic progress label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const Scaffold(body: WorkspaceProgress(label: '正在测试')),
        ),
      ),
    );
    expect(find.bySemanticsLabel('正在测试'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    semantics.dispose();
  });

  testWidgets(
    'desktop navigation responds to keyboard shortcuts and focus traversal',
    (tester) async {
      tester.view.physicalSize = const Size(1250, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = createAppRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          theme: ThemeData(platform: TargetPlatform.macOS),
        ),
      );
      await tester.pumpAndSettle();
      final tools = find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('工具'),
      );
      await tester.tap(tools);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(GoRouter.of(tester.element(find.text('检查当前网络'))), router);
      expect(router.routeInformationProvider.value.uri.path, '/');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, isNotNull);
    },
  );
}
