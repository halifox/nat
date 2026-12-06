import 'package:flutter/widgets.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/reports/diagnostic_findings.dart';
import 'package:nat_tester/reports/diagnostic_summary.dart';
import 'package:nat_tester/stun.dart';

void main() {
  final chinese = lookupAppLocalizations(const Locale('zh', 'CN'));
  test('shareable summary excludes untrusted report text and endpoints', () {
    final reachable = NatReachability.reachable.name;
    final record = DiagnosticRecord(
      'imported 10.0.0.2',
      'SSID example',
      DateTime.utc(2026),
      {
        'IPv4.reachability': reachable,
        'IPv4.mappedAddress': '203.0.113.1:9000',
        'IPv6.legacyNatType': 'imported-secret',
        'IPv6.classificationStatus': 'nodeUnsupported',
      },
    );
    final summary = diagnosticSummary(record, chinese);
    expect(summary, contains('IPv4 可达性 可达'));
    expect(summary, contains('IPv6 分类状态 节点不支持'));
    expect(summary, isNot(contains('203.0.113.1')));
    expect(summary, isNot(contains('10.0.0.2')));
    expect(summary, isNot(contains('SSID example')));
    expect(summary, isNot(contains('imported-secret')));
    final english = diagnosticSummary(
      record,
      lookupAppLocalizations(const Locale('en')),
    );
    expect(english, contains('IPv4 Reachability Reachable'));
    expect(
      english,
      contains('IPv6 Classification status Server does not support this test'),
    );
    expect(english, isNot(contains('203.0.113.1')));
    expect(english, isNot(contains('imported-secret')));
  });

  test('quick scan distinguishes the five outcomes and routes a next step', () {
    final reachable = NatReachability.reachable.name;
    for (final (fields, headline, path) in [
      (
        {
          'IPv4.classificationStatus': 'classified',
          'IPv4.reachability': reachable,
        },
        '检测完成',
        '/tools/nat/lifetime',
      ),
      (
        {
          'runStatus': 'partial',
          'IPv4.udpControl': 'behaviorServerReplied',
          'IPv4.classificationStatus': 'insufficientEvidence',
        },
        '检测部分完成',
        '/tools/nat',
      ),
      ({'IPv4.bindingStatus': 'timeout'}, 'UDP 查询超时', '/tools/sampling'),
      (
        {'runStatus': 'cancelled', 'IPv4.reachability': reachable},
        '检测已停止',
        null,
      ),
      (
        {
          'IPv4.classificationStatus': 'nodeUnsupported',
          'IPv4.reachability': reachable,
        },
        '节点能力有限',
        '/tools/stun/capabilities',
      ),
    ]) {
      final record = DiagnosticRecord('一键检测', '测试', DateTime.utc(2026), fields);
      expect(runHeadline(record, chinese), headline);
      expect(diagnosticNextStep(record), path);
    }
  });
}
