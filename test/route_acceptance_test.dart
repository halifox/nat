import 'support/test_localizations.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/app_router.dart';
import 'package:nat_tester/app/quick_scan_page.dart';
import 'package:nat_tester/pages/turn_diagnostics_page.dart';
import 'package:nat_tester/peer/inbound_pair_page.dart';
import 'package:nat_tester/peer/peer_session_page.dart';
import 'package:nat_tester/protocol/protocol_pages.dart';

void main() {
  testWidgets('tool links carry their mode and configured server', (
    tester,
  ) async {
    final router = createAppRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: testLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();

    router.go('/tools/stun?server=stuns%3Adiagnostic.example%3A5349');
    await tester.pumpAndSettle();
    expect(find.text('stuns:diagnostic.example:5349'), findsOneWidget);

    router.go('/tools/turn/transports');
    await tester.pumpAndSettle();
    final turn = tester.widget<TurnDiagnosticsPage>(
      find.byType(TurnDiagnosticsPage),
    );
    expect(turn.mode, TurnDiagnosticsMode.transports);

    router.go('/tools/protocol/self-test');
    await tester.pumpAndSettle();
    final protocol = tester.widget<ProtocolToolsPage>(
      find.byType(ProtocolToolsPage),
    );
    expect(protocol.tool, ProtocolTool.selfTest);

    router.go('/tools/quick');
    await tester.pumpAndSettle();
    expect(find.byType(QuickScanPage), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/tools');

    router.go('/tools/nat/inbound');
    await tester.pumpAndSettle();
    expect(find.byType(InboundPairPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an invitation opens a join form before connecting', (
    tester,
  ) async {
    final router = createAppRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: testLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();

    const invite =
        'purenat://join?server=https%3A%2F%2Fdiagnostic.example&code=DEMO1234';
    router.go(invite);
    await tester.pumpAndSettle();
    final form = tester.widget<PeerSessionPage>(find.byType(PeerSessionPage));
    expect(form.mode, 'join');
    expect(
      Uri.parse(form.initialInvite!).queryParameters,
      Uri.parse(invite).queryParameters,
    );
    expect(find.text(form.initialInvite!), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a retired route lands on the current tool', (tester) async {
    final router = createAppRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        locale: testLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    router.go('/turn');
    await tester.pumpAndSettle();
    expect(find.byType(TurnDiagnosticsPage), findsOneWidget);
  });

  testWidgets(
    'legacy history, server and inbound links keep their destination',
    (tester) async {
      final router = createAppRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          locale: testLocale,
          supportedLocales: testSupportedLocales,
          localizationsDelegates: testLocalizationsDelegates,
          routerConfig: router,
        ),
      );
      for (final (oldPath, newPath) in [
        ('/history/import', '/reports/import'),
        ('/history/example', '/reports/example'),
        ('/servers', '/settings/servers'),
        ('/tools/nat/inbound', '/sessions/inbound'),
      ]) {
        router.go('$oldPath?source=old');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(router.routeInformationProvider.value.uri.path, newPath);
        expect(
          router.routeInformationProvider.value.uri.queryParameters['source'],
          'old',
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
}
