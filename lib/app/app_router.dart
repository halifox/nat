import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nat_tester/app/app_shell.dart';
import 'package:nat_tester/app/catalog_page.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/app/server_catalog_page.dart';
import 'package:nat_tester/pages/history_page.dart';
import 'package:nat_tester/pages/nat_diagnostics_page.dart';
import 'package:nat_tester/pages/peer_pages.dart';
import 'package:nat_tester/pages/sampling_page.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

const _destinations = [overview, tools, sessions, reports, servers];
const _tools = [quick, nat, sampling, udpSize, turn];
const _oldPaths = {
  '/nat': '/tools/nat',
  '/nodes': '/tools/sampling',
  '/padding': '/tools/udp-size',
  '/direct': '/sessions/direct',
  '/turn': '/tools/turn',
};

GoRouter createAppRouter() => GoRouter(
  redirect: (_, state) => _oldPaths[state.uri.path],
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigation) => AppShell(
        navigation: navigation,
        destinations: _destinations,
        title: _title(state.uri.path, navigation.currentIndex),
      ),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const CatalogPage(
                groups: {
                  '开始检测': [quick, nat, sampling],
                  '继续排查': [sessions, reports],
                },
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/tools',
              builder: (_, _) => const CatalogPage(groups: {'诊断工具': _tools}),
              routes: [
                _page('quick', const NatDiagnosticsPage()),
                _page('nat', const NatDiagnosticsPage()),
                _page('sampling', const SamplingPage()),
                _page('udp-size', const SamplingPage(padding: true)),
                _page('turn', const TurnPage()),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/sessions',
              builder: (_, _) => const CatalogPage(
                groups: {
                  '连接测试': [direct],
                },
              ),
              routes: [_page('direct', const DirectPage())],
            ),
          ],
        ),
        StatefulShellBranch(routes: [_page('/history', const HistoryPage())]),
        StatefulShellBranch(
          routes: [_page('/servers', const ServerCatalogPage())],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('页面无法打开')),
    body: DiagnosticLayout(
      children: [
        const Text('此页面已移动或地址无效。'),
        FilledButton(
          onPressed: () => context.go('/'),
          child: const Text('返回概览'),
        ),
      ],
    ),
  ),
);

GoRoute _page(String path, Widget page) =>
    GoRoute(path: path, builder: (_, _) => page);

String _title(String path, int branch) {
  for (final link in [..._tools, direct]) {
    if (link.path == path) return link.title;
  }
  return _destinations[branch].title;
}
