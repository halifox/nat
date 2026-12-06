import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:nat_tester/pages/history_page.dart';
import 'package:nat_tester/pages/nat_diagnostics_page.dart';
import 'package:nat_tester/pages/peer_pages.dart';
import 'package:nat_tester/pages/sampling_page.dart';

void main() {
  runApp(const ProviderScope(child: NatTesterApp()));
}

enum DiagnosticRoute {
  nat('/nat', 'NAT 诊断', Icons.router_outlined, NatDiagnosticsPage()),
  nodes('/nodes', '节点与稳定性', Icons.monitor_heart_outlined, SamplingPage()),
  padding(
    '/padding',
    'UDP 大包测试',
    Icons.inventory_2_outlined,
    SamplingPage(padding: true),
  ),
  history('/history', '历史与报告', Icons.history, HistoryPage()),
  direct('/direct', '双设备直连', Icons.device_hub_outlined, DirectPage()),
  turn('/turn', 'TURN 诊断', Icons.swap_horiz, TurnPage());

  const DiagnosticRoute(this.path, this.title, this.icon, this.view);
  final String path;
  final String title;
  final IconData icon;
  final Widget view;
}

class NatTesterApp extends StatefulWidget {
  const NatTesterApp({super.key});

  @override
  State<NatTesterApp> createState() => _NatTesterAppState();
}

class _NatTesterAppState extends State<NatTesterApp> {
  final _router = _DiagnosticRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xff007c70),
      brightness: brightness,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    title: 'NAT Tester',
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('zh'), Locale('en')],
    routerDelegate: _router,
    routeInformationParser: const _DiagnosticRouteParser(),
  );
}

class _DiagnosticRouteParser extends RouteInformationParser<DiagnosticRoute> {
  const _DiagnosticRouteParser();

  @override
  Future<DiagnosticRoute> parseRouteInformation(
    RouteInformation routeInformation,
  ) async => DiagnosticRoute.values.firstWhere(
    (route) => route.path == routeInformation.uri.path,
    orElse: () => DiagnosticRoute.nat,
  );

  @override
  RouteInformation restoreRouteInformation(DiagnosticRoute configuration) =>
      RouteInformation(uri: Uri(path: configuration.path));
}

class _DiagnosticRouter extends RouterDelegate<DiagnosticRoute>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<DiagnosticRoute> {
  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final _history = <DiagnosticRoute>[];
  var _selected = DiagnosticRoute.nat;

  @override
  DiagnosticRoute get currentConfiguration => _selected;

  void _select(DiagnosticRoute route) {
    if (route == _selected) return;
    _history.add(_selected);
    _selected = route;
    notifyListeners();
  }

  @override
  Future<bool> popRoute() async {
    if (await navigatorKey.currentState?.maybePop() == true) return true;
    if (_history.isEmpty) return false;
    _selected = _history.removeLast();
    notifyListeners();
    return true;
  }

  @override
  Future<void> setNewRoutePath(DiagnosticRoute configuration) async {
    _selected = configuration;
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    pages: [
      MaterialPage<void>(
        key: const ValueKey('diagnostics-shell'),
        name: _selected.path,
        child: _DiagnosticShell(selected: _selected, onSelect: _select),
      ),
    ],
    onDidRemovePage: (_) {},
  );
}

class _DiagnosticShell extends StatefulWidget {
  const _DiagnosticShell({required this.selected, required this.onSelect});
  final DiagnosticRoute selected;
  final ValueChanged<DiagnosticRoute> onSelect;

  @override
  State<_DiagnosticShell> createState() => _DiagnosticShellState();
}

class _DiagnosticShellState extends State<_DiagnosticShell> {
  final scaffold = GlobalKey<ScaffoldState>();

  DiagnosticRoute get selected => widget.selected;
  ValueChanged<DiagnosticRoute> get onSelect => widget.onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final wide = size.maxWidth >= 780;
      const mobile = [
        DiagnosticRoute.nat,
        DiagnosticRoute.nodes,
        DiagnosticRoute.history,
      ];
      final mobileIndex = mobile.indexOf(selected);
      return Scaffold(
        key: scaffold,
        appBar: AppBar(title: Text(selected.title)),
        drawer: wide
            ? null
            : Drawer(
                child: SafeArea(
                  child: ListView(
                    children: [
                      const ListTile(title: Text('NAT Tester')),
                      for (final route in DiagnosticRoute.values)
                        ListTile(
                          selected: route == selected,
                          leading: Icon(route.icon),
                          title: Text(route.title),
                          onTap: () {
                            scaffold.currentState?.closeDrawer();
                            onSelect(route);
                          },
                        ),
                    ],
                  ),
                ),
              ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: mobileIndex < 0 ? mobile.length : mobileIndex,
                onDestinationSelected: (index) {
                  if (index == mobile.length) {
                    scaffold.currentState?.openDrawer();
                  } else {
                    onSelect(mobile[index]);
                  }
                },
                destinations: [
                  for (final route in mobile)
                    NavigationDestination(
                      icon: Icon(route.icon),
                      label: switch (route) {
                        DiagnosticRoute.nat => '诊断',
                        DiagnosticRoute.nodes => '节点',
                        _ => '报告',
                      },
                    ),
                  const NavigationDestination(
                    icon: Icon(Icons.apps),
                    label: '更多',
                  ),
                ],
              ),
        body: SafeArea(
          top: false,
          child: Row(
            children: [
              if (wide) ...[
                NavigationRail(
                  extended: size.maxWidth >= 1080,
                  labelType: size.maxWidth >= 1080
                      ? null
                      : NavigationRailLabelType.all,
                  scrollable: true,
                  selectedIndex: selected.index,
                  onDestinationSelected: (index) =>
                      onSelect(DiagnosticRoute.values[index]),
                  destinations: [
                    for (final route in DiagnosticRoute.values)
                      NavigationRailDestination(
                        icon: Icon(route.icon),
                        label: Text(route.title),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: IndexedStack(
                  index: selected.index,
                  sizing: StackFit.expand,
                  children: [
                    for (final route in DiagnosticRoute.values)
                      TickerMode(enabled: route == selected, child: route.view),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
