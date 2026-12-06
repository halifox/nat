import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'protocol/dtls_socket.dart';

part 'stun/nat_detector.dart';
part 'stun/stun_packet.dart';
part 'stun/udp_channel.dart';

part 'stun/binding_monitor.dart';
part 'stun/direct_probe.dart';
part 'stun/turn_probe.dart';
part 'stun/turn_integrity.dart';

enum NatReachability { reachable, udpBlocked, undetermined }

enum NatMappingBehavior {
  endpointIndependent,
  addressDependent,
  addressAndPortDependent,
  unsupported,
  undetermined,
}

enum NatFilteringBehavior {
  endpointIndependent,
  addressDependent,
  addressAndPortDependent,
  unsupported,
  undetermined,
}

enum NatProbeStatus { yes, no, unsupported, undetermined }

enum NatCapabilitySupport { supported, unsupported, unknown }

enum NatLegacyType {
  openInternet,
  fullCone,
  restrictedCone,
  portRestrictedCone,
  symmetric,
  symmetricUdpFirewall,
  udpBlocked,
  unknown,
}

typedef StunEndpoint = ({InternetAddress address, int port});

String _endpointLabel(StunEndpoint endpoint) {
  final host = endpoint.address.address;
  return endpoint.address.type == InternetAddressType.IPv6
      ? '[$host]:${endpoint.port}'
      : '$host:${endpoint.port}';
}

class NatServerCapabilities {
  const NatServerCapabilities({
    this.otherAddress = NatCapabilitySupport.unknown,
    this.responseOrigin = NatCapabilitySupport.unknown,
    this.changeRequest = NatCapabilitySupport.unknown,
    this.responsePort = NatCapabilitySupport.unknown,
    this.padding = NatCapabilitySupport.unknown,
  });

  final NatCapabilitySupport otherAddress;
  final NatCapabilitySupport responseOrigin;
  final NatCapabilitySupport changeRequest;
  final NatCapabilitySupport responsePort;
  final NatCapabilitySupport padding;
}

class NatBehaviorReport {
  const NatBehaviorReport({
    required this.reachability,
    required this.serverEndpoint,
    required this.localAddress,
    this.mappedAddress,
    this.isNatted,
    this.mappingBehavior = NatMappingBehavior.undetermined,
    this.filteringBehavior = NatFilteringBehavior.undetermined,
    this.bindingLifetimeEstimate,
    this.hairpinning = NatProbeStatus.undetermined,
    this.fragmentHandling = NatProbeStatus.undetermined,
    this.algDetected,
    this.serverCapabilities = const NatServerCapabilities(),
    this.legacyNatType = NatLegacyType.unknown,
    this.warnings = const [],
  });

  final NatReachability reachability;
  final String serverEndpoint;
  final String localAddress;
  final String? mappedAddress;
  final bool? isNatted;
  final NatMappingBehavior mappingBehavior;
  final NatFilteringBehavior filteringBehavior;
  final Duration? bindingLifetimeEstimate;
  final NatProbeStatus hairpinning;
  final NatProbeStatus fragmentHandling;
  final bool? algDetected;
  final NatServerCapabilities serverCapabilities;
  final NatLegacyType legacyNatType;
  final List<String> warnings;
}
