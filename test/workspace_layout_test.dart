import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/app_router.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';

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

  for (final width in [360.0, 1250.0]) {
    testWidgets('all ${_paths.length} workspaces render at width $width', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await DiagnosticHistory.instance.load();
        await AppPreferences.instance.load();
      });
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final router = createAppRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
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
    });
  }
}
