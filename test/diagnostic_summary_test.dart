import 'package:flutter_test/flutter_test.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/reports/diagnostic_findings.dart';
import 'package:nat_tester/reports/diagnostic_summary.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';

void main() {
  test('shareable summary excludes untrusted report text and endpoints', () {
    final reachable = ValueFormatters.formatEnum(NatReachability.reachable);
    final record = DiagnosticRecord(
      'imported 10.0.0.2',
      'SSID example',
      DateTime.utc(2026),
      {
        'IPv4 可达性': reachable,
        'IPv4 公网映射': '203.0.113.1:9000',
        'IPv6 NAT 类型': 'imported-secret',
        'IPv6 分类状态': '节点不支持',
      },
    );
    final summary = diagnosticSummary(record);
    expect(summary, contains('IPv4 可达性 $reachable'));
    expect(summary, contains('IPv6 分类状态 节点不支持'));
    expect(summary, isNot(contains('203.0.113.1')));
    expect(summary, isNot(contains('10.0.0.2')));
    expect(summary, isNot(contains('SSID example')));
    expect(summary, isNot(contains('imported-secret')));
  });

  test('quick scan distinguishes the five outcomes and routes a next step', () {
    final reachable = ValueFormatters.formatEnum(NatReachability.reachable);
    for (final (fields, headline, path) in [
      (
        {'IPv4 分类状态': '已分类', 'IPv4 可达性': reachable},
        '检测完成',
        '/tools/nat/lifetime',
      ),
      (
        {'运行状态': '部分完成', 'IPv4 UDP 对照': '行为节点已回复', 'IPv4 分类状态': '无充分证据'},
        '检测部分完成',
        '/tools/nat',
      ),
      ({'IPv4 基础查询状态': '超时'}, 'UDP 查询超时', '/tools/sampling'),
      ({'运行状态': '已中止', 'IPv4 可达性': reachable}, '检测已停止', null),
      (
        {'IPv4 分类状态': '节点不支持', 'IPv4 可达性': reachable},
        '节点能力有限',
        '/tools/stun/capabilities',
      ),
    ]) {
      final record = DiagnosticRecord('一键检测', '测试', DateTime.utc(2026), fields);
      expect(runHeadline(record), headline);
      expect(diagnosticNextStep(record), path);
    }
  });
}
