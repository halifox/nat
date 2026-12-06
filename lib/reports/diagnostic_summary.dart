import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/reports/diagnostic_findings.dart';
import 'package:nat_tester/value_formatters.dart';

const _verificationOutcomes = {'双向中继成功', '收到匹配的独立连接回执', '收到匹配的请求并发送回执'};
const _statusFields = ['可达性', '映射行为', '过滤行为', 'NAT 类型', '分类状态'];
final _safeStatuses = {
  '已结束',
  '已中止',
  '部分完成',
  '未执行',
  '节点不支持',
  '无充分证据',
  '已分类',
  for (final status in [
    ...NatReachability.values,
    ...NatMappingBehavior.values,
    ...NatFilteringBehavior.values,
    ...NatLegacyType.values,
  ])
    ValueFormatters.formatEnum(status),
};

/// Formats only recognized status values. Imported reports can contain
/// arbitrary data, so user-supplied text stays in the full report.
String diagnosticSummary(DiagnosticRecord record) {
  final values = record.values;
  final lines = [
    'NAT Toolbox 网络诊断',
    '时间 ${record.time.toUtc().toIso8601String()}',
    if (_safeStatuses.contains(values['运行状态'])) '运行 ${values['运行状态']}',
    for (final family in ['IPv4', 'IPv6'])
      for (final field in _statusFields)
        if (_safeStatuses.contains(values['$family $field']))
          '$family $field ${values['$family $field']}',
    for (final family in diagnosticFamilies(values)) ...[
      if (hasUdpReply(values, family)) '$family UDP 已收到回复',
      if (values['$family 基础查询状态'] == '超时') '$family 基础查询超时',
      if (values.containsKey('$family 公网映射'))
        '$family 公网映射 ${hasPublicMapping(values, family) ? '已观察到' : '未观察到'}',
    ],
  ];
  if (diagnosticFamilies(values).isEmpty) {
    for (final field in _statusFields) {
      if (_safeStatuses.contains(values[field])) {
        lines.add('$field ${values[field]}');
      }
    }
    for (final field in ['数据交换', '结果']) {
      if (_verificationOutcomes.contains(values[field])) {
        lines.add('$field ${values[field]}');
      }
    }
    if (values['双向连通路径'] case final String paths
        when RegExp(r'^\d{1,3} / \d{1,3}$').hasMatch(paths)) {
      lines.add('双向连通路径 $paths');
    }
  }
  if (lines.length == 2) lines.add('详情请查看原始报告。');
  return lines.join('\n');
}
