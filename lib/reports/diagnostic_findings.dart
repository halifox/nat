import 'package:nat_tester/l10n/app_localizations.dart';
import 'dart:io';

import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';

const _families = ['IPv4', 'IPv6'];
const nodeUnsupported = 'nodeUnsupported';

List<String> diagnosticFamilies(Map<String, Object?> values) => [
  for (final family in _families)
    if (values.keys.any((key) => key.startsWith('$family.'))) family,
];

bool hasUdpReply(Map<String, Object?> values, String family) =>
    values['$family.reachability'] == NatReachability.reachable.name ||
    values['$family.udpControl'] == 'behaviorServerReplied';

bool hasPublicMapping(Map<String, Object?> values, String family) {
  final observation = values['$family.mappedAddress'];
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

String runHeadline(DiagnosticRecord record, AppLocalizations l10n) {
  final values = record.values;
  final families = diagnosticFamilies(values);
  if (values['runStatus'] == 'cancelled') return l10n.scanCancelled;
  if (families.isEmpty) return l10n.noDiagnosticConclusion;
  if (families.every((family) => !hasUdpReply(values, family)) &&
      families.any((family) => values['$family.bindingStatus'] == 'timeout')) {
    return l10n.udpQueryTimedOut;
  }
  if (families.any(
    (family) => values['$family.classificationStatus'] == nodeUnsupported,
  )) {
    return l10n.limitedServerCapabilities;
  }
  if (values['runStatus'] == 'partial') return l10n.scanPartial;
  return l10n.scanCompleted;
}

String? diagnosticNextStep(DiagnosticRecord record) {
  final values = record.values;
  final families = diagnosticFamilies(values);
  if (values['runStatus'] == 'cancelled' || families.isEmpty) return null;
  if (families.any(
    (family) => values['$family.classificationStatus'] == nodeUnsupported,
  )) {
    return '/tools/stun/capabilities';
  }
  if (families.any((family) => !hasUdpReply(values, family))) {
    return '/tools/sampling';
  }
  if (families.any(
    (family) => values['$family.classificationStatus'] != 'classified',
  )) {
    return '/tools/nat';
  }
  return '/tools/nat/lifetime';
}
