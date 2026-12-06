import 'package:nat_tester/stun.dart';
import 'package:nat_tester/l10n/app_localizations.dart';

String reportTitle(AppLocalizations l10n, String type) => switch (type) {
  'quickScan' => l10n.quickScan,
  'nat' => l10n.natDiagnostics,
  'turn.single' => l10n.turnRelayVerification,
  'turn.transports' => l10n.turnTransportMatrix,
  'turn.lifecycle' => l10n.turnAllocationLifecycle,
  'udpSize' => l10n.udpLargePackets,
  'sampling' => l10n.serverStability,
  'directUdp' => l10n.manualUdpDirect,
  'controlledEcho' => l10n.controlledEcho,
  'turnLoopback' => l10n.udpTurnLoopback,
  'inboundPair' => l10n.inboundPair,
  'stunCapabilities' => l10n.stunCapabilities,
  'stunBinding' => l10n.stunBindingQuery,
  'advanced.interfaces' => l10n.networkInterfaces,
  'advanced.dualStack' => l10n.dualStackAndTranslation,
  'advanced.topology' => l10n.natTopology,
  'advanced.portAllocation' => l10n.portAllocation,
  'advanced.lifetime' => l10n.udpMappingLifetime,
  'advanced.hairpin' => l10n.natHairpin,
  'advanced.gatewayMapping' => l10n.gatewayTemporaryMapping,
  'icePair' => l10n.iceConnectivity,
  'coordinatedUdp' => l10n.coordinatedUdp,
  _ => type,
};

String reportField(AppLocalizations l10n, String key) {
  final separator = key.startsWith('IPv4.') || key.startsWith('IPv6.')
      ? '.'
      : ' · ';
  final index = key.indexOf(separator);
  if (index > 0) {
    final prefix = key.substring(0, index);
    final field = key.substring(index + separator.length);
    return '$prefix · ${reportField(l10n, field)}';
  }
  return switch (key) {
    'runStatus' => l10n.runStatus,
    'reachability' => l10n.reachability,
    'mappingBehavior' => l10n.mappingBehavior,
    'filteringBehavior' => l10n.filteringBehavior,
    'legacyNatType' => l10n.legacyNatType,
    'classificationStatus' => l10n.classificationStatus,
    'mappedAddress' => l10n.publicMappedAddress,
    'status' => l10n.status,
    'natDetected' => l10n.natPresent,
    'localEndpoint' => l10n.localEndpoint,
    'serverEndpoint' => l10n.stunServerEndpoint,
    'responseSource' => l10n.stunResponseSourceValue('').trim(),
    'behaviorServer' => l10n.natBehaviorServer,
    'server' || 'servers' => l10n.servers,
    'addressFamily' => l10n.addressFamily,
    'transport' => l10n.transport,
    'mappingLifetimeMs' => l10n.estimatedMappingLifetime,
    'hairpinning' || 'localHairpin' => l10n.hairpinSupport,
    'fragmentHandling' => l10n.fragmentHandling,
    'capturedPacketCount' => l10n.applicationPackets,
    'clientAddressFamily' => l10n.clientAddressFamily,
    'relayAddressFamily' => l10n.relayAddressFamily,
    'relayTransport' => l10n.relayTransport,
    'roundTripMs' || 'elapsedMs' => l10n.roundTrip,
    'releaseConfirmed' => l10n.releaseConfirmed,
    'startedAt' => l10n.startedAt,
    'finishedAt' => l10n.finishedAt,
    'interfaceAddressesChanged' => l10n.interfaceSnapshotChanged,
    'gateway' => l10n.gateway,
    'protocol' => l10n.protocol,
    'gatewayWan' => l10n.gatewayWan,
    'wanSource' => l10n.wanSource,
    'externalAddress' => l10n.externalAddress,
    'mappedPort' => l10n.mappedPort,
    'listeningPort' => l10n.listeningPort,
    'leaseSeconds' => l10n.leaseSeconds,
    'mappedEndpoint' => l10n.mappedEndpoint,
    'maxIdleSeconds' => l10n.maxIdleSeconds,
    'confirmedIdleSeconds' => l10n.confirmedIdleSeconds,
    'localUdpPort' => l10n.localUdpPort,
    'localSourcePort' => l10n.localSourcePort,
    'targetEndpoint' => l10n.targetEndpoint,
    'peerEndpoint' => l10n.observedPeer,
    'observedAddress' => l10n.observedAddress,
    'observedPort' => l10n.observedPort,
    'replyReceived' => l10n.replyReceived,
    'verifiedAt' => l10n.verifiedAt,
    'role' => l10n.peerRole,
    'relayA' => l10n.relayA,
    'relayB' => l10n.relayB,
    'successful' => l10n.samplesSucceeded,
    'timedOut' => l10n.samplesTimedOut,
    'retransmissions' => l10n.samplesRetransmitted,
    'medianRtt' => l10n.medianRtt,
    'latestMappedAddress' => l10n.latestMappedAddress,
    'mappingChanges' => l10n.mappingChanges,
    'udpSentReceived' => l10n.udpSentReceived,
    'samplesPerGroup' => l10n.samplesPerGroup,
    'intervalMs' => l10n.sampleInterval,
    _ => key,
  };
}

String reportStatus(AppLocalizations l10n, String value) => switch (value) {
  'completed' => l10n.statusCompleted,
  'cancelled' => l10n.statusCancelled,
  'partial' => l10n.statusPartial,
  'notRun' => l10n.statusNotRun,
  'nodeUnsupported' => l10n.statusNodeUnsupported,
  'insufficientEvidence' => l10n.statusInsufficientEvidence,
  'classified' => l10n.statusClassified,
  'reachable' => l10n.statusReachable,
  'udpBlocked' => l10n.statusUdpBlocked,
  'undetermined' => l10n.statusUndetermined,
  'endpointIndependent' => l10n.statusEndpointIndependent,
  'addressDependent' => l10n.statusAddressDependent,
  'addressAndPortDependent' => l10n.statusAddressAndPortDependent,
  'unsupported' => l10n.statusUnsupported,
  'openInternet' => l10n.statusOpenInternet,
  'fullCone' => l10n.statusFullCone,
  'restrictedCone' => l10n.statusRestrictedCone,
  'portRestrictedCone' => l10n.statusPortRestrictedCone,
  'symmetric' => l10n.statusSymmetric,
  'symmetricUdpFirewall' => l10n.statusSymmetricUdpFirewall,
  'unknown' => l10n.statusUnknown,
  'succeeded' => l10n.relaySucceeded,
  'receiptVerified' => l10n.matchingReceipt,
  'requestVerified' => l10n.matchingRequest,
  'listener' => l10n.listeningDevice,
  'verifier' => l10n.verifyingDevice,
  'both' => l10n.bothAddressFamilies,
  'ipv4' => l10n.ipv4Only,
  'ipv6' => l10n.ipv6Only,
  'yes' || 'supported' => l10n.probeSupported,
  'no' => l10n.probeNotSupported,
  _ => value,
};

String diagnosticEnumLabel(AppLocalizations l10n, Enum? value) =>
    switch (value) {
      null => '-',
      NatProbeStatus.yes ||
      NatCapabilitySupport.supported => l10n.probeSupported,
      NatProbeStatus.no ||
      NatCapabilitySupport.unsupported => l10n.probeNotSupported,
      NatProbeStatus.unsupported => l10n.probeUnavailable,
      _ => reportStatus(l10n, value.name),
    };

String diagnosticBoolLabel(AppLocalizations l10n, bool? value) =>
    switch (value) {
      true => l10n.answerYes,
      false => l10n.answerNo,
      null => '-',
    };

String diagnosticDurationLabel(AppLocalizations l10n, Duration? value) {
  if (value == null) return '-';
  if (value.inMilliseconds < 1000) {
    return l10n.durationMilliseconds(value.inMilliseconds);
  }
  if (value.inSeconds < 60) return l10n.durationSeconds(value.inSeconds);
  if (value.inMinutes < 60) return l10n.durationMinutes(value.inMinutes);
  final hours = l10n.durationHours(value.inHours);
  final minutes = value.inMinutes.remainder(60);
  return minutes == 0 ? hours : '$hours ${l10n.durationMinutes(minutes)}';
}

String reportNetwork(AppLocalizations l10n, String name) =>
    name.isEmpty ? l10n.unnamedNetwork : name;
