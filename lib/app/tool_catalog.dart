import 'package:material_ui/material_ui.dart';

typedef ToolLink = ({String title, String path, IconData icon});

const overview = (title: '概览', path: '/', icon: Icons.dashboard_outlined);
const tools = (title: '工具', path: '/tools', icon: Icons.build_outlined);
const sessions = (title: '联测', path: '/sessions', icon: Icons.device_hub);
const reports = (title: '历史与报告', path: '/reports', icon: Icons.history);
const servers = (
  title: '服务器',
  path: '/settings/servers',
  icon: Icons.dns_outlined,
);
const settings = (
  title: '设置',
  path: '/settings',
  icon: Icons.settings_outlined,
);

const quick = (
  title: '一键检测',
  path: '/tools/quick',
  icon: Icons.play_circle_outline,
);
const nat = (title: 'NAT 诊断', path: '/tools/nat', icon: Icons.router_outlined);
const sampling = (
  title: '节点与稳定性',
  path: '/tools/sampling',
  icon: Icons.monitor_heart_outlined,
);
const udpSize = (
  title: 'UDP 大包测试',
  path: '/tools/udp-size',
  icon: Icons.inventory_2_outlined,
);
const turn = (title: 'TURN 诊断', path: '/tools/turn', icon: Icons.swap_horiz);
const direct = (
  title: '手工 UDP 直连',
  path: '/sessions/direct',
  icon: Icons.cable,
);
const legacyTurn = (
  title: 'UDP TURN 回环',
  path: '/tools/turn/loopback',
  icon: Icons.sync_alt,
);

const inbound = (
  title: '双端入站测试',
  path: '/sessions/inbound',
  icon: Icons.call_received_outlined,
);
const echo = (
  title: '受控回包探测',
  path: '/sessions/echo',
  icon: Icons.compare_arrows,
);
