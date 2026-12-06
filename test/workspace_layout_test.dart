import 'support/test_localizations.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/app_router.dart';
import 'package:nat_tester/advanced/advanced_network_page.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/main.dart';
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
    DiagnosticHistory.testInstance = DiagnosticHistory(directory: temporary);
  });
  tearDownAll(() async {
    DiagnosticHistory.testInstance = null;
    messenger.setMockMethodCallHandler(paths, null);
    await temporary.delete(recursive: true);
  });

  for (final locale in const [Locale('zh', 'CN'), Locale('en')]) {
    for (final (width, height, scale, brightness) in [
      (360.0, 780.0, 1.0, Brightness.light),
      (844.0, 390.0, 1.0, Brightness.light),
      (690.0, 720.0, 1.0, Brightness.light),
      (1080.0, 780.0, 1.0, Brightness.light),
      (1536.0, 900.0, 1.0, Brightness.dark),
      (390.0, 800.0, 2.0, Brightness.dark),
    ]) {
      testWidgets(
        'renders ${_paths.length} routes at ${width}x$height, text ×$scale, ${brightness.name}, $locale',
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
              locale: locale,
              localizationsDelegates: testLocalizationsDelegates,
              supportedLocales: testSupportedLocales,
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
          final untranslatedByPath = <String, Set<String>>{};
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
            expect(
              find.text(lookupAppLocalizations(locale).pageUnavailable),
              findsNothing,
              reason: path,
            );
            if (locale.languageCode == 'en') {
              final untranslated = tester
                  .widgetList<Text>(find.byType(Text))
                  .map(
                    (text) => text.data ?? text.textSpan?.toPlainText() ?? '',
                  )
                  .where(
                    (text) =>
                        text != '简体中文' &&
                        RegExp(r'[\u4E00-\u9FFF]').hasMatch(text),
                  )
                  .toSet();
              if (untranslated.isNotEmpty) {
                untranslatedByPath[path] = untranslated;
              }
            }
            expect(tester.takeException(), isNull, reason: path);
          }
          expect(untranslatedByPath, isEmpty);
        },
      );
    }
  }

  testWidgets('uses the system locale and reacts to saved language changes', (
    tester,
  ) async {
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.localesTestValue = const [Locale('en')];
    addTearDown(dispatcher.clearLocalesTestValue);
    await tester.runAsync(AppPreferences.instance.load);
    addTearDown(() => AppPreferences.instance.saveLanguage(AppLanguage.system));
    await tester.pumpWidget(const NatTesterApp());
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
    await tester.runAsync(
      () => AppPreferences.instance.saveLanguage(AppLanguage.simplifiedChinese),
    );
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsWidgets);
    await tester.runAsync(
      () => AppPreferences.instance.saveLanguage(AppLanguage.system),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
  });

  testWidgets('network interface JSON is identical after a locale switch', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final locale = ValueNotifier(const Locale('zh', 'CN'));
    addTearDown(locale.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: locale,
        builder: (context, language, child) => MaterialApp(
          locale: language,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          home: child,
        ),
        child: const Scaffold(body: AdvancedNetworkPage()),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('读取网络接口'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    final evidence = find.textContaining('"interfaces"');
    expect(evidence, findsOneWidget);
    final before = tester.widget<Text>(evidence).data;
    expect(before, contains('"addresses"'));
    expect(before, contains('"index"'));
    locale.value = const Locale('en');
    await tester.pumpAndSettle();
    expect(find.text('Observations'), findsOneWidget);
    expect(find.text('Full test evidence'), findsOneWidget);
    expect(tester.widget<Text>(evidence).data, before);
  });

  for (final locale in const [Locale('zh', 'CN'), Locale('en')]) {
    final l10n = lookupAppLocalizations(locale);
    testWidgets(
      'large text report localizes findings and preserves evidence in $locale',
      (tester) async {
        final address = '[2001:db8:1234:5678:9abc:def0:1234:5678]:54321';
        final log = List.filled(
          45,
          'STUN Binding $address · received',
        ).join('\n');
        final record = DiagnosticRecord(
          'quickScan',
          'Redacted IPv6 sample',
          DateTime.utc(2026),
          {
            'runStatus': 'partial',
            'IPv6.mappedAddress': address,
            'IPv6.udpControl': 'behaviorServerReplied',
            'IPv6.classificationStatus': 'nodeUnsupported',
            'steps': log,
          },
        );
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
            locale: locale,
            supportedLocales: testSupportedLocales,
            localizationsDelegates: testLocalizationsDelegates,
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
        expect(find.text(l10n.limitedServerCapabilities), findsOneWidget);
        expect(find.text(l10n.udpReplyReceived), findsOneWidget);
        expect(
          find.text(l10n.copyRedactedSummary).hitTestable(),
          findsOneWidget,
        );
        final evidence = find.text(l10n.fullDiagnosticEvidence);
        await tester.dragUntilVisible(
          evidence.hitTestable(),
          find.byType(ListView).first,
          const Offset(0, -250),
        );
        await tester.tap(evidence.hitTestable());
        await tester.pumpAndSettle();
        expect(find.byType(SelectionArea), findsWidgets);
        expect(find.textContaining(address), findsOneWidget);
        expect(find.textContaining('"IPv6.mappedAddress"'), findsOneWidget);
        expect(record.toJson()['version'], 2);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('reduced motion exposes a semantic progress label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      MaterialApp(
        locale: testLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,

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
          locale: testLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,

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
