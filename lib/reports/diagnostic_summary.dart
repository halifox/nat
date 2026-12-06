import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';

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
  ];
  if (!lines.skip(2).any((line) => line.startsWith('IPv'))) {
    lines.add('详情请查看原始报告。');
  }
  return lines.join('\n');
}
