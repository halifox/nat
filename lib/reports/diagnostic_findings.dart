import 'dart:io';

import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';

const _families = ['IPv4', 'IPv6'];
const nodeUnsupported = '节点不支持';

List<String> diagnosticFamilies(Map<String, Object?> values) => [
  for (final family in _families)
    if (values.keys.any((key) => key.startsWith('$family '))) family,
];

bool hasUdpReply(Map<String, Object?> values, String family) =>
    values['$family 可达性'] ==
        ValueFormatters.formatEnum(NatReachability.reachable) ||
    values['$family UDP 对照'] == '行为节点已回复';

bool hasPublicMapping(Map<String, Object?> values, String family) {
  final observation = values['$family 公网映射'];
  if (observation is! String) return false;
  final endpoint = observation.trim();
  if (InternetAddress.tryParse(endpoint) != null) return true;
  final match = RegExp(
    r'^(?:\[([^\]]+)\]|([^:]+)):(\d{1,5})$',
  ).firstMatch(endpoint);
  if (match == null) return false;
  final port = int.parse(match[3]!);
  return port <= 65535 &&
      InternetAddress.tryParse(match[1] ?? match[2]!) != null;
}

String runHeadline(DiagnosticRecord record) {
  final values = record.values;
  final families = diagnosticFamilies(values);
  if (values['运行状态'] == '已中止') return '检测已停止';
  if (families.isEmpty) return '暂无诊断结论';
  if (families.every((family) => !hasUdpReply(values, family)) &&
      families.any((family) => values['$family 基础查询状态'] == '超时')) {
    return 'UDP 查询超时';
  }
  if (families.any((family) => values['$family 分类状态'] == nodeUnsupported)) {
    return '节点能力有限';
  }
  if (values['运行状态'] == '部分完成') return '检测部分完成';
  return '检测完成';
}

String? diagnosticNextStep(DiagnosticRecord record) {
  final values = record.values;
  final families = diagnosticFamilies(values);
  if (values['运行状态'] == '已中止' || families.isEmpty) return null;
  if (families.any((family) => values['$family 分类状态'] == nodeUnsupported)) {
    return '/tools/stun/capabilities';
  }
  if (families.any((family) => !hasUdpReply(values, family))) {
    return '/tools/sampling';
  }
  if (families.any((family) => values['$family 分类状态'] != '已分类')) {
    return '/tools/nat';
  }
  return '/tools/nat/lifetime';
}
