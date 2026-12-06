import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:nat_tester/stun.dart';

import 'gateway_mapping.dart';

typedef InterfaceObservation = ({
  String name,
  int index,
  List<InternetAddress> addresses,
});

extension InterfaceObservationJson on InterfaceObservation {
  Map<String, Object?> toJson() => {
    'name': name,
    'index': index,
    'addresses': [for (final address in addresses) address.address],
  };
}

Future<List<InterfaceObservation>> interfaceSnapshot() async {
  final interfaces = await NetworkInterface.list(includeLinkLocal: true);
  return [
    for (final interface in interfaces)
      (
        name: interface.name,
        index: interface.index,
        addresses: interface.addresses,
      ),
  ];
}

Set<String> interfaceIdentity(List<InterfaceObservation> interfaces) => {
  for (final interface in interfaces)
    for (final address in interface.addresses)
      '${interface.index}/${interface.name}/${address.address}',
};

Future<bool?> interfaceChangedSince(List<InterfaceObservation> before) async {
  try {
    final current = interfaceIdentity(await interfaceSnapshot());
    final previous = interfaceIdentity(before);
    return previous.length != current.length || !current.containsAll(previous);
  } on SocketException {
    return null;
  }
}

Future<Map<String, Object?>> checkDualStack({
  required String server,
  required String? nat64StunHost,
}) async {
  final results = await Future.wait([
    _bindingPath(server, InternetAddressType.IPv4),
    _bindingPath(server, InternetAddressType.IPv6),
    discoverDns64(),
    if (nat64StunHost != null) _testNat64Stun(nat64StunHost),
  ]);
  return {
    'IPv4 UDP': results[0],
    'IPv6 UDP': results[1],
    'DNS64': results[2],
    if (nat64StunHost != null) 'nat64UdpControl': results[3],
  };
}

Future<Object> _bindingPath(String server, InternetAddressType family) async {
  try {
    final session = await StunSamplingSession.open(server, type: family);
    try {
      final result = await session.probe();
      return {'localPort': session.localPort, ...result.toJson()};
    } on Exception catch (error) {
      return error.toString();
    } finally {
      await session.close();
    }
  } on Exception catch (error) {
    return error.toString();
  }
}

Future<List<InternetAddress>> _lookup(String host, InternetAddressType type) =>
    InternetAddress.lookup(
      host,
      type: type,
    ).timeout(const Duration(seconds: 5));

Future<Object> discoverDns64({
  Future<List<InternetAddress>> Function(String, InternetAddressType) lookup =
      _lookup,
}) async {
  try {
    final answers = await lookup('ipv4only.arpa.', InternetAddressType.IPv6);
    final ipv6Answers = answers.where((address) {
      if (address.type != InternetAddressType.IPv6) return false;
      final bytes = address.rawAddress;
      // Some system resolvers expose A records as IPv4-mapped IPv6 addresses.
      final mapped =
          bytes.take(10).every((byte) => byte == 0) &&
          bytes[10] == 255 &&
          bytes[11] == 255;
      return !mapped;
    }).toList();
    final prefixes = <String>{};
    for (final count in [32, 40, 48, 56, 64, 96]) {
      final first = <String>{};
      final second = <String>{};
      for (final address in ipv6Answers) {
        final bytes = address.rawAddress;
        final prefix = _prefixLabel(bytes, count);
        final embedded = _embeddedIpv4(bytes, count).join('.');
        if (embedded == '192.0.0.170') first.add(prefix);
        if (embedded == '192.0.0.171') second.add(prefix);
      }
      prefixes.addAll(first.intersection(second));
    }
    return {
      'AAAA': ipv6Answers.map((address) => address.address).toList(),
      'synthesizedPrefixes': prefixes.toList(),
      'conclusion': prefixes.isEmpty ? 'noDns64Pair' : 'dns64Observed',
    };
  } on Exception catch (error) {
    return {'conclusion': 'dns64Inconclusive', 'details': '$error'};
  }
}

Future<Object> _testNat64Stun(String server) async {
  try {
    final address = server.trim().replaceFirst(RegExp(r'^stun:(?://)?'), '');
    final host = Uri.parse('udp://$address').host;
    if (host.isEmpty || InternetAddress.tryParse(host) != null) {
      return 'requiresAOnlyStun';
    }
    final addresses = await _lookup(host, InternetAddressType.IPv4);
    final v6 = await _lookup(host, InternetAddressType.IPv6);
    final expectedIpv4 = addresses.map((address) => address.address).toSet();
    final dns = await discoverDns64();
    final prefixes = dns is Map ? dns['synthesizedPrefixes'] as List? : null;
    final synthesized = <String>{};
    for (final address in v6) {
      for (final count in [32, 40, 48, 56, 64, 96]) {
        final raw = address.rawAddress;
        if (prefixes?.contains(_prefixLabel(raw, count)) == true &&
            expectedIpv4.contains(_embeddedIpv4(raw, count).join('.'))) {
          synthesized.add(address.address);
        }
      }
    }
    if (synthesized.isEmpty) {
      return 'noMatchingSynthesizedIpv6';
    }
    final uri = Uri.parse('udp://$address');
    return {
      for (final ipv6 in synthesized)
        ipv6: await _bindingPath(
          'stun:[$ipv6]:${uri.hasPort ? uri.port : 3478}',
          InternetAddressType.IPv6,
        ),
    };
  } on Exception catch (error) {
    return error.toString();
  }
}

String _prefixLabel(Uint8List raw, int count) {
  final bytes = Uint8List(16)..setRange(0, count ~/ 8, raw);
  return '${InternetAddress.fromRawAddress(bytes, type: InternetAddressType.IPv6).address}/$count';
}

List<int> _embeddedIpv4(Uint8List raw, int count) {
  var offset = count ~/ 8;
  return List.generate(4, (_) {
    if (offset == 8) offset++;
    return raw[offset++];
  });
}

Future<Map<String, Object?>> comparePortAllocation({
  required String first,
  required String second,
  required InternetAddress? source,
  required InternetAddressType family,
  required int sourcePort,
}) async {
  final session = await StunSamplingSession.open(
    first,
    source: source,
    type: family,
    localPort: sourcePort,
  );
  try {
    final samples = <BindingSample>[];
    for (final alternate in <String?>[null, second, null]) {
      samples.add(await session.probe(alternateServer: alternate));
    }
    final outboundA = samples[0];
    final outboundB = samples[1];
    final repeatedA = samples[2];
    final firstPort = outboundA.mapping == null
        ? null
        : int.tryParse(outboundA.mapping!.split(':').last);
    final conclusion = switch (samples) {
      _ when samples.any((sample) => !sample.succeeded) =>
        'insufficientMappingReplies',
      _ when outboundA.server == outboundB.server => 'sameStunDestination',
      _ when outboundA.mapping != repeatedA.mapping => 'unstableMapping',
      _ when outboundA.mapping != outboundB.mapping =>
        'endpointDependentMapping',
      _ => 'sameMappingForDestinations',
    };
    return {
      'localUdpPort': session.localPort,
      'explicitSource': source?.address,
      'firstExternalPortPreserved': firstPort == null
          ? null
          : firstPort == session.localPort,
      'conclusion': conclusion,
      'samples': samples.map((sample) => sample.toJson()).toList(),
    };
  } finally {
    await session.close();
  }
}

Future<Map<String, Object?>> compareTopology({
  required String server,
  required InternetAddress? source,
  required String gatewayText,
  required String gatewayWanText,
  required Uri? httpsObservation,
}) async {
  final report = await NatDetector.fromUri(
    server,
    localIp: source?.address,
  ).detect();
  final external = _mappedAddress(report.mappedAddress);
  final gateway = InternetAddress.tryParse(gatewayText.trim());
  var wan = InternetAddress.tryParse(gatewayWanText.trim());
  String? error;
  var wanSource = wan == null ? null : 'manualInput';
  if (wan == null && gateway != null) {
    try {
      wan = await natPmpExternalAddress(gateway, source: source);
      wanSource = 'gatewayNatPmpSource';
    } on Exception catch (failure) {
      error = '$failure';
    }
  }
  final shared = wan != null && isSharedIpv4(wan);
  final natEvidence = switch ((wan, external)) {
    (null, _) => 'missingGatewayWan',
    (_, null) => 'missingStunMapping',
    (final wan?, final external?) when wan.type != external.type =>
      'wanAndStunFamilyMismatch',
    (final wan?, final external?) when wan == external => 'gatewayMatchesStun',
    _ when shared => 'cgnatEvidence',
    _ when isPrivateIpv4(wan!) => 'upstreamNatEvidence',
    _ => 'wanAndStunDiffer',
  };
  return {
    'localEndpoint': report.localAddress,
    'stunEndpoint': report.serverEndpoint,
    'stunMappedEndpoint': report.mappedAddress,
    'gatewayWan': wan?.address,
    'wanSource': wanSource,
    'wanQueryError': ?error,
    if (httpsObservation != null)
      'independentHttpsObservation': await _readHttpsAddress(httpsObservation),
    'conclusion': natEvidence,
  };
}

InternetAddress? _mappedAddress(String? mapping) {
  if (mapping == null) return null;
  final uri = Uri.tryParse('udp://$mapping');
  return uri == null ? null : InternetAddress.tryParse(uri.host);
}

Future<Object> _readHttpsAddress(Uri endpoint) async {
  if (endpoint.scheme != 'https' ||
      endpoint.host.isEmpty ||
      endpoint.userInfo.isNotEmpty ||
      endpoint.hasFragment) {
    return 'invalidHttpsObservationUrl';
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  const timeout = Duration(seconds: 5);
  try {
    final request = await client.getUrl(endpoint).timeout(timeout);
    request.followRedirects = false;
    final response = await request.close().timeout(timeout);
    if (response.statusCode != 200) return 'HTTP ${response.statusCode}';
    final bytes = await response
        .fold<List<int>>([], (buffer, chunk) {
          if (buffer.length + chunk.length > 512) {
            throw const FormatException('diagnostic.httpsAddressTooLarge');
          }
          return buffer..addAll(chunk);
        })
        .timeout(timeout);
    return InternetAddress.tryParse(
          String.fromCharCodes(bytes).trim(),
        )?.address ??
        'httpsAddressNotPlainIp';
  } on Exception catch (error) {
    return error.toString();
  } finally {
    client.close(force: true);
  }
}
