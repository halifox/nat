import 'package:flutter_test/flutter_test.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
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
}
