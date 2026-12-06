import 'support/test_localizations.dart';

import 'package:duo_kit/duo_kit.dart';
import 'package:duo_kit/testing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/app_router.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

void main() {
  final iOS = TargetPlatformVariant.only(TargetPlatform.iOS);

  testWidgets(
    'moves navigation below the system controls and across displays',
    (tester) async {
      final router = createAppRouter();
      addTearDown(router.dispose);
      final pose = ValueNotifier(FoldTestPose.duoCoverWithOcclusions);
      addTearDown(pose.dispose);
      await _setPose(tester, pose, pose.value);
      await tester.pumpWidget(
        MaterialApp.router(
          locale: testLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,

          routerConfig: router,
          builder: (context, child) => _DuoWindow(pose: pose, child: child!),
        ),
      );
      await tester.pumpAndSettle();

      final rail = find.byType(NavigationRail);
      expect(rail, findsOneWidget);
      expect(tester.getTopLeft(rail), const Offset(382, 170));

      final tools = find.descendant(of: rail, matching: find.text('工具'));
      await tester.tap(tools);
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/tools');

      await _setPose(tester, pose, FoldTestPose.duoInnerPortrait);
      expect(rail, findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/tools');

      await _setPose(tester, pose, FoldTestPose.duoInnerSplitViewLeft);
      expect(rail, findsOneWidget);
      expect(tester.getTopLeft(rail).dx, 0);
      expect(router.routeInformationProvider.value.uri.path, '/tools');
      expect(tester.takeException(), isNull);
    },
    variant: iOS,
  );

  testWidgets('keeps a node draft and puts its picker beside the fold', (
    tester,
  ) async {
    final router = createAppRouter();
    addTearDown(router.dispose);
    final pose = ValueNotifier(FoldTestPose.duoCoverWithOcclusions);
    addTearDown(pose.dispose);
    await _setPose(tester, pose, pose.value);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: testLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,

        routerConfig: router,
        builder: (context, child) => _DuoWindow(pose: pose, child: child!),
      ),
    );
    await tester.pumpAndSettle();

    final options = find.text('节点、地址族与预设');
    await tester.tap(options);
    await tester.pumpAndSettle();
    final node = find.widgetWithText(TextField, '基础 STUN 节点');
    const draft = 'stun:duo-draft.example:3478';
    await tester.enterText(node, draft);
    await tester.pumpAndSettle();

    await _setPose(tester, pose, FoldTestPose.duoHalfOpenedLandscape);
    expect(router.routeInformationProvider.value.uri.path, '/');
    expect(tester.widget<TextField>(node).controller?.text, draft);
    final fold = FoldGeometry.fromMediaQuery(pose.value.data).division!.bounds;
    expect(tester.getRect(node).right, lessThanOrEqualTo(fold.left));

    await tester.ensureVisible(node);
    await tester.pumpAndSettle();
    final picker = find.descendant(
      of: node,
      matching: find.byTooltip('从服务器目录选择'),
    );
    await tester.tap(picker.hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester.getRect(find.byType(AlertDialog)).left,
      greaterThanOrEqualTo(fold.right),
    );
    final dialog = find.byType(AlertDialog);
    Navigator.of(tester.element(dialog)).pop();
    await tester.pumpAndSettle();

    await _setPose(tester, pose, FoldTestPose.duoCoverWithOcclusions);
    expect(tester.widget<TextField>(node).controller?.text, draft);
    expect(tester.takeException(), isNull);
  }, variant: iOS);

  testWidgets('places evidence below a horizontal fold and keeps its state', (
    tester,
  ) async {
    final pose = ValueNotifier(FoldTestPose.duoInnerPortrait);
    addTearDown(pose.dispose);
    await _setPose(tester, pose, pose.value);
    await tester.pumpWidget(
      MaterialApp(
        locale: testLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,

        builder: (context, child) => _DuoWindow(pose: pose, child: child!),
        home: const Scaffold(
          body: WorkspacePanes(
            primary: [Text('诊断进度')],
            supporting: [
              ExpansionTile(
                title: Text('技术证据'),
                children: [Text('收到了 UDP 响应')],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('技术证据'));
    await tester.pumpAndSettle();

    await _setPose(tester, pose, FoldTestPose.duoHalfOpenedPortrait);
    final fold = FoldGeometry.fromMediaQuery(pose.value.data).division!.bounds;
    expect(tester.getRect(find.text('诊断进度')).bottom, lessThan(fold.top));
    expect(tester.getRect(find.text('技术证据')).top, greaterThan(fold.bottom));
    expect(find.text('收到了 UDP 响应'), findsOneWidget);

    await _setPose(tester, pose, FoldTestPose.duoCoverWithOcclusions);
    expect(find.text('收到了 UDP 响应'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: iOS);
}

Future<void> _setPose(
  WidgetTester tester,
  ValueNotifier<FoldTestPose> pose,
  FoldTestPose value,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = value.data.size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  pose.value = value;
  await tester.pumpAndSettle();
}

class _DuoWindow extends StatelessWidget {
  const _DuoWindow({required this.pose, required this.child});

  final ValueListenable<FoldTestPose> pose;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: pose,
    child: child,
    builder: (context, pose, child) => FoldBridgeScope(
      verticalBarEdge: switch (pose) {
        FoldTestPose.duoInnerSplitViewLeft ||
        FoldTestPose.duoCoverLandscapeLeft => FoldVerticalBarEdge.leading,
        FoldTestPose.duoCoverWithOcclusions ||
        FoldTestPose.duoCover ||
        FoldTestPose.duoCoverLandscapeRight ||
        FoldTestPose.duoHalfOpenedLandscape ||
        FoldTestPose.duoInnerLandscape => FoldVerticalBarEdge.trailing,
        _ => FoldVerticalBarEdge.unspecified,
      },
      child: MediaQuery(data: pose.data, child: child!),
    ),
  );
}
