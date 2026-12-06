import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/reports/report_labels.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/reports/diagnostic_findings.dart';

const _statusFields = [
  'reachability',
  'mappingBehavior',
  'filteringBehavior',
  'legacyNatType',
  'classificationStatus',
];
final _safeStatuses = {
  'completed',
  'cancelled',
  'partial',
  'notRun',
  'nodeUnsupported',
  'insufficientEvidence',
  'classified',
  for (final status in [
    ...NatReachability.values,
    ...NatMappingBehavior.values,
    ...NatFilteringBehavior.values,
    ...NatLegacyType.values,
  ])
    status.name,
};

/// Formats only recognized status values. Imported reports can contain
/// arbitrary data, so user-supplied text stays in the full report.
String diagnosticSummary(DiagnosticRecord record, AppLocalizations l10n) {
  final values = record.values;
  final lines = [
    'NAT Toolbox · ${l10n.networkDiagnostics}',
    '${l10n.summaryTime} ${record.time.toUtc().toIso8601String()}',
    if (_safeStatuses.contains(values['runStatus']))
      '${l10n.runStatus} ${reportStatus(l10n, values['runStatus']! as String)}',
    for (final family in ['IPv4', 'IPv6'])
      for (final field in _statusFields)
        if (_safeStatuses.contains(values['$family.$field']))
          '$family ${reportField(l10n, field)} ${reportStatus(l10n, values['$family.$field']! as String)}',
    for (final family in diagnosticFamilies(values)) ...[
      if (hasUdpReply(values, family)) '$family ${l10n.udpReplyReceived}',
      if (values['$family.bindingStatus'] == 'timeout')
        '$family ${l10n.queryTimedOut}',
      if (values.containsKey('$family.mappedAddress'))
        '$family ${l10n.publicMappedAddress} ${hasPublicMapping(values, family) ? l10n.observed : l10n.notObserved}',
    ],
  ];
  if (diagnosticFamilies(values).isEmpty) {
    for (final field in _statusFields) {
      if (_safeStatuses.contains(values[field])) {
        lines.add(
          '${reportField(l10n, field)} ${reportStatus(l10n, values[field]! as String)}',
        );
      }
    }
    final outcome = switch (values['status']) {
      'succeeded' => l10n.relaySucceeded,
      'receiptVerified' => l10n.matchingReceipt,
      'requestVerified' => l10n.matchingRequest,
      _ => null,
    };
    if (outcome != null) lines.add(outcome);
    if ((values['verifiedPaths'], values['totalPaths']) case (
      final int verified,
      final int total,
    ) when verified >= 0 && total >= verified && total <= 999) {
      lines.add('${l10n.roundTripVerified} $verified / $total');
    }
  }
  if (lines.length == 2) lines.add(l10n.summarySeeReport);
  return lines.join('\n');
}
