import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/advanced/advanced_network_page.dart';
import 'package:nat_tester/app/app_shell.dart';
import 'package:nat_tester/app/catalog_page.dart';
import 'package:nat_tester/app/quick_scan_page.dart';
import 'package:nat_tester/app/server_catalog_page.dart';
import 'package:nat_tester/app/settings_page.dart';
import 'package:nat_tester/app/session_hub.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/pages/history_page.dart';
import 'package:nat_tester/pages/nat_diagnostics_page.dart';
import 'package:nat_tester/pages/peer_pages.dart';
import 'package:nat_tester/pages/report_detail_page.dart';
import 'package:nat_tester/pages/sampling_page.dart';
import 'package:nat_tester/pages/turn_diagnostics_page.dart';
import 'package:nat_tester/peer/active_probe_page.dart';
import 'package:nat_tester/peer/inbound_pair_page.dart';
import 'package:nat_tester/peer/peer_session_page.dart';
import 'package:nat_tester/protocol/protocol_pages.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

typedef _ToolPage = ({ToolLink link, Widget page});
const _destinations = [overview, tools, sessions, reports, settings];

_ToolPage _tool(ToolLink link, Widget page) => (link: link, page: page);

_ToolPage _topic(String title, String path, IconData icon, Widget page) =>
    _tool((title: title, path: '/tools/$path', icon: icon), page);

_ToolPage _natTool(String name, AdvancedNetworkMode mode) => _topic(
  mode.label,
  'nat/$name',
  Icons.router_outlined,
  AdvancedNetworkPage(mode: mode),
);

final _toolGroups = <String, List<_ToolPage>>{
  '观察 UDP 与公网映射': [
    _topic('STUN 查询', 'stun', Icons.public, const StunToolsPage()),
    _topic(
      'STUN 节点能力',
      'stun/capabilities',
      Icons.dns_outlined,
      const StunToolsPage(capabilities: true),
    ),
  ],
  '检查地址族与本机网络': [
    _topic(
      'IPv4／IPv6 与 DNS64／NAT64',
      'paths/dual-stack',
      Icons.alt_route,
      const AdvancedNetworkPage(mode: AdvancedNetworkMode.dualStack),
    ),
  ],
  '比较节点和报文大小': [
    _tool(sampling, const SamplingPage()),
    _tool(udpSize, const SamplingPage(padding: true)),
  ],
  '分析 NAT 与网关': [
    _tool(nat, const NatDiagnosticsPage()),
    _natTool('topology', AdvancedNetworkMode.topology),
    _natTool('port-allocation', AdvancedNetworkMode.portAllocation),
    _natTool('lifetime', AdvancedNetworkMode.lifetime),
    _natTool('hairpin', AdvancedNetworkMode.hairpin),
    _natTool('port-mapping', AdvancedNetworkMode.gatewayMapping),
  ],
  '验证 TURN 中继': [
    _tool(turn, const TurnDiagnosticsPage()),
    _topic(
      'TURN 传输矩阵',
      'turn/transports',
      Icons.account_tree_outlined,
      const TurnDiagnosticsPage(mode: TurnDiagnosticsMode.transports),
    ),
    _topic(
      'TURN 生命周期',
      'turn/lifecycle',
      Icons.timer_outlined,
      const TurnDiagnosticsPage(mode: TurnDiagnosticsMode.lifecycle),
    ),
    _tool(legacyTurn, const TurnPage()),
  ],
  '构造或检查协议报文': [
    _topic(
      '报文解析',
      'protocol/inspect',
      Icons.data_object,
      const ProtocolToolsPage(),
    ),
    _topic(
      '构造 STUN 请求',
      'protocol/request',
      Icons.send_outlined,
      const ProtocolToolsPage(tool: ProtocolTool.request),
    ),
    _topic(
      '本地协议自测',
      'protocol/self-test',
      Icons.fact_check_outlined,
      const ProtocolToolsPage(tool: ProtocolTool.selfTest),
    ),
  ],
};

const _network = (title: '网络接口', path: '/network', icon: Icons.lan_outlined);
const _create = (title: '创建联测', path: '/sessions/new', icon: Icons.add_link);
const _join = (
  title: '加入联测',
  path: '/sessions/join',
  icon: Icons.qr_code_scanner,
);
const _oldPaths = {
  '/nat': '/tools/nat',
  '/nodes': '/tools/sampling',
  '/padding': '/tools/udp-size',
  '/direct': '/sessions/direct',
  '/servers': '/settings/servers',
  '/tools/nat/controlled-echo': '/sessions/echo',
  '/tools/nat/inbound': '/sessions/inbound',
  '/turn': '/tools/turn',
  '/tools/paths': '/tools/paths/dual-stack',
  '/tools/nat/alg': '/tools/nat',
  '/tools/nat/mapping': '/tools/nat',
  '/tools/nat/filtering': '/tools/nat',
};

GoRouter createAppRouter() => GoRouter(
  redirect: (_, state) {
    final uri = state.uri;
    if (uri.scheme == 'purenat' && uri.host == 'join') {
      return Uri(
        path: _join.path,
        queryParameters: {'invite': uri.toString()},
      ).toString();
    }
    final oldReport =
        uri.path == '/history' || uri.path.startsWith('/history/');
    final target = oldReport
        ? uri.path.replaceFirst('/history', '/reports')
        : _oldPaths[uri.path];
    return target == null ? null : uri.replace(path: target).toString();
  },
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigation) => AppShell(
        navigation: navigation,
        destinations: [
          for (final link in _destinations) _localizedLink(context, link),
        ],
        title: _localizedLabel(
          context,
          _title(state.uri.path, navigation.currentIndex),
        ),
        canReturnToBranch:
            state.uri.path != _destinations[navigation.currentIndex].path,
      ),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const QuickScanPage(home: true),
              routes: [
                _page('network', const AdvancedNetworkPage()),
                GoRoute(
                  path: 'diagnostics/run/:id',
                  builder: (_, state) =>
                      DiagnosticRunPage(id: state.pathParameters['id']!),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/tools',
              builder: (context, _) => CatalogPage(
                adaptive: true,
                groups: {
                  for (final group in _toolGroups.entries)
                    _localizedLabel(context, group.key): [
                      for (final item in group.value)
                        _localizedLink(context, item.link),
                      if (group.key == '检查地址族与本机网络')
                        _localizedLink(context, _network),
                    ],
                },
              ),
              routes: [
                GoRoute(
                  path: 'protocol',
                  builder: (context, _) => CatalogPage(
                    groups: {
                      _localizedLabel(context, '协议工具'): [
                        for (final item in _toolGroups['构造或检查协议报文']!)
                          _localizedLink(context, item.link),
                      ],
                    },
                  ),
                ),
                GoRoute(
                  path: 'udp',
                  builder: (context, _) => CatalogPage(
                    groups: {
                      _localizedLabel(context, 'UDP 检测'): [
                        _localizedLink(context, sampling),
                        _localizedLink(context, udpSize),
                      ],
                    },
                  ),
                ),
                GoRoute(
                  path: 'network',
                  builder: (context, _) => CatalogPage(
                    groups: {
                      _localizedLabel(context, '本机网络'): [
                        _localizedLink(context, _network),
                        for (final item in _toolGroups['检查地址族与本机网络']!)
                          _localizedLink(context, item.link),
                      ],
                    },
                  ),
                ),
                GoRoute(
                  path: 'quick',
                  builder: (_, state) => QuickScanPage(
                    key: ValueKey(state.uri.queryParameters['preset']),
                    preset: state.uri.queryParameters['preset'],
                  ),
                ),
                for (final item in _toolGroups.values.expand((group) => group))
                  _toolRoute(item),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/sessions',
              builder: (_, _) => const SessionHub(),
              routes: [
                GoRoute(
                  path: 'new',
                  builder: (_, state) => PeerSessionPage(
                    mode: 'create',
                    initialServer: state.uri.queryParameters['server'],
                  ),
                ),
                GoRoute(
                  path: 'join',
                  builder: (_, state) => PeerSessionPage(
                    mode: 'join',
                    initialInvite: state.uri.queryParameters['invite'],
                  ),
                ),
                _page('direct', const DirectPage()),
                _page('inbound', const InboundPairPage()),
                _page('echo', const ActiveProbePage()),
                GoRoute(
                  path: ':sessionId',
                  builder: (_, state) => PeerSessionPage(
                    sessionId: state.pathParameters['sessionId'],
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/reports',
              builder: (_, _) => const HistoryPage(),
              routes: [
                _page('import', const ReportImportPage()),
                GoRoute(
                  path: 'compare',
                  builder: (_, state) => ReportComparisonPage(
                    first: state.uri.queryParameters['first'],
                    second: state.uri.queryParameters['second'],
                  ),
                ),
                GoRoute(
                  path: ':reportId',
                  builder: (_, state) =>
                      ReportDetailPage(id: state.pathParameters['reportId']!),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (_, _) => const SettingsPage(),
              routes: [
                _page('permissions', const PermissionsPage()),
                _page('servers', const ServerCatalogPage()),
                _page('presets', const PresetsPage()),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: Text(_localizedLabel(context, '页面无法打开'))),
    body: DiagnosticLayout(
      children: [
        Text(_localizedLabel(context, '此页面已移动或地址无效。')),
        M3EButton.filled(
          onPressed: () => context.go('/'),
          child: Text(_localizedLabel(context, '返回概览')),
        ),
      ],
    ),
  ),
);

GoRoute _toolRoute(_ToolPage item) => GoRoute(
  path: item.link.path.substring('/tools/'.length),
  builder: (_, state) {
    final server = state.uri.queryParameters['server'];
    if (server == null) return item.page;
    final key = ValueKey(server);
    return switch (item.page) {
      StunToolsPage(:final capabilities) => StunToolsPage(
        key: key,
        initialServer: server,
        capabilities: capabilities,
      ),
      NatDiagnosticsPage() => NatDiagnosticsPage(
        key: key,
        initialServer: server,
      ),
      TurnDiagnosticsPage(:final mode) => TurnDiagnosticsPage(
        key: key,
        initialServer: server,
        mode: mode,
      ),
      _ => item.page,
    };
  },
);

GoRoute _page(String path, Widget page) =>
    GoRoute(path: path, builder: (_, _) => page);

String _title(String path, int branch) {
  if (path.startsWith('/diagnostics/run/')) return '网络诊断';
  if (path.startsWith('/reports/')) {
    return switch (path) {
      '/reports/import' => '导入报告',
      '/reports/compare' => '报告对比',
      _ => '报告详情',
    };
  }
  if (path == '/settings/permissions') return '网络与相机权限';
  if (path == '/settings/presets') return '诊断预设';
  for (final link in [
    for (final group in _toolGroups.values) ...group.map((item) => item.link),
    _network,
    _create,
    _join,
    direct,
    inbound,
    echo,
    servers,
  ]) {
    if (link.path == path) return link.title;
  }
  return _destinations[branch].title;
}

ToolLink _localizedLink(BuildContext context, ToolLink link) => (
  title: _localizedLabel(context, link.title),
  path: link.path,
  icon: link.icon,
);

String _localizedLabel(BuildContext context, String label) {
  final l10n = AppLocalizations.of(context)!;
  return switch (label) {
    '概览' => l10n.overview,
    '诊断' => l10n.diagnostics,
    '工具' => l10n.tools,
    '联测' => l10n.peerTests,
    '报告' => l10n.reports,
    '历史与报告' => l10n.historyAndReports,
    '设置' => l10n.settings,
    '服务器' => l10n.servers,
    'NAT 诊断' => l10n.natDiagnostics,
    'TURN 诊断' => l10n.turnDiagnostics,
    '网络接口' => l10n.networkInterfaces,
    '观察 UDP 与公网映射' => l10n.udpPublicMapping,
    '检查地址族与本机网络' => l10n.localNetworkAndFamilies,
    '比较节点和报文大小' => l10n.compareServersAndSizes,
    '分析 NAT 与网关' => l10n.natAndGateways,
    '验证 TURN 中继' => l10n.verifyTurnRelays,
    '构造或检查协议报文' => l10n.buildOrInspectPackets,
    'STUN 查询' => l10n.stunBinding,
    'STUN 节点能力' => l10n.stunCapabilities,
    'IPv4／IPv6 与 DNS64／NAT64' => l10n.dualStackAndTranslation,
    'TURN 传输矩阵' => l10n.turnTransportMatrix,
    'TURN 生命周期' => l10n.turnLifecycle,
    '报文解析' => l10n.inspectPacket,
    '构造 STUN 请求' => l10n.buildStunRequest,
    '本地协议自测' => l10n.protocolSelfTest,
    '节点与稳定性' => l10n.serverStability,
    'UDP 大包测试' => l10n.udpLargePackets,
    'NAT 拓扑线索' => l10n.natTopology,
    '端口分配与映射' => l10n.portAllocation,
    'UDP 映射寿命' => l10n.udpMappingLifetime,
    'NAT 回环' => l10n.natHairpin,
    '网关临时端口映射' => l10n.gatewayTemporaryMapping,
    '手工 UDP 直连' => l10n.manualUdpDirect,
    'UDP TURN 回环' => l10n.udpTurnLoopback,
    '双端入站测试' => l10n.inboundTest,
    '受控回包探测' => l10n.controlledEcho,
    '创建联测' => l10n.createPeerTest,
    '加入联测' => l10n.joinPeerTest,
    '网络诊断' => l10n.networkDiagnostics,
    '导入报告' => l10n.importReport,
    '报告对比' => l10n.compareReports,
    '报告详情' => l10n.reportDetails,
    '诊断预设' => l10n.diagnosticPresets,
    '页面无法打开' => l10n.pageUnavailable,
    '此页面已移动或地址无效。' => l10n.invalidPage,
    '返回概览' => l10n.backToOverview,
    '网络与相机权限' => l10n.networkAndCameraPermissions,
    '协议工具' => l10n.protocolTools,
    'UDP 检测' => l10n.udpTests,
    '本机网络' => l10n.localNetwork,
    _ => label,
  };
}
