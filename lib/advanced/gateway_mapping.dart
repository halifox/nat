import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

enum GatewayProtocol { pcp, natPmp, upnp }

enum MappedTransport {
  udp(17, 1),
  tcp(6, 2);

  const MappedTransport(this.number, this.pmpOpcode);
  final int number;
  final int pmpOpcode;
}

bool isPrivateIpv4(InternetAddress address) {
  if (address.type != InternetAddressType.IPv4) return false;
  final bytes = address.rawAddress;
  return bytes[0] == 10 ||
      (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
      (bytes[0] == 192 && bytes[1] == 168);
}

bool isSharedIpv4(InternetAddress address) {
  if (address.type != InternetAddressType.IPv4) return false;
  final bytes = address.rawAddress;
  return bytes[0] == 100 && bytes[1] >= 64 && bytes[1] <= 127;
}

class GatewayLease {
  GatewayLease({
    required this.externalAddress,
    required this.externalPort,
    required this.internalPort,
    required this.duration,
    required this.remove,
  });

  final InternetAddress externalAddress;
  final int externalPort;
  final int internalPort;
  final Duration duration;
  final Future<void> Function() remove;
}

Future<InternetAddress> natPmpExternalAddress(
  InternetAddress gateway, {
  InternetAddress? source,
}) async {
  _validateGateway(gateway, source);
  final reply = await _gatewayRequest(
    gateway,
    source,
    Uint8List.fromList([0, 0]),
    (data) => data.length == 12 && data[0] == 0 && data[1] == 128,
  );
  _checkResult('NAT-PMP', ByteData.sublistView(reply).getUint16(2));
  return InternetAddress.fromRawAddress(reply.sublist(8, 12));
}

Future<GatewayLease> createPcpLease({
  required InternetAddress gateway,
  required InternetAddress source,
  required int localPort,
  required MappedTransport transport,
  required Duration duration,
}) async {
  _validateGateway(gateway, source);
  _validateLease(localPort, duration);
  final random = Random.secure();
  final nonce = Uint8List.fromList(
    List.generate(12, (_) => random.nextInt(256)),
  );
  final reply = await _pcpMap(
    gateway: gateway,
    source: source,
    transport: transport,
    port: localPort,
    lifetime: duration.inSeconds,
    nonce: nonce,
  );
  return GatewayLease(
    externalAddress: reply.address,
    externalPort: reply.port,
    internalPort: localPort,
    duration: Duration(seconds: reply.lifetime),
    remove: () async {
      await _pcpMap(
        gateway: gateway,
        source: source,
        transport: transport,
        port: localPort,
        lifetime: 0,
        nonce: nonce,
        externalPort: reply.port,
        externalAddress: reply.address,
      );
    },
  );
}

Future<GatewayLease> createNatPmpLease({
  required InternetAddress gateway,
  required InternetAddress source,
  required int localPort,
  required MappedTransport transport,
  required Duration duration,
}) async {
  _validateGateway(gateway, source);
  _validateLease(localPort, duration);
  final publicAddress = await natPmpExternalAddress(gateway, source: source);
  final reply = await _natPmpMap(
    gateway: gateway,
    source: source,
    transport: transport,
    port: localPort,
    lifetime: duration.inSeconds,
  );
  return GatewayLease(
    externalAddress: publicAddress,
    externalPort: reply.port,
    internalPort: localPort,
    duration: Duration(seconds: reply.lifetime),
    remove: () async {
      await _natPmpMap(
        gateway: gateway,
        source: source,
        transport: transport,
        port: localPort,
        lifetime: 0,
      );
    },
  );
}

void _validateGateway(InternetAddress gateway, InternetAddress? source) {
  if ((!isPrivateIpv4(gateway) && !isSharedIpv4(gateway)) ||
      (source != null && source.type != InternetAddressType.IPv4)) {
    throw const FormatException('diagnostic.invalidGatewaySource');
  }
}

void _validateLease(int localPort, Duration duration) {
  RangeError.checkValueInInterval(localPort, 1, 65535, 'localPort');
  RangeError.checkValueInInterval(duration.inSeconds, 1, 120, 'duration');
}

Future<({int port, int lifetime})> _natPmpMap({
  required InternetAddress gateway,
  required InternetAddress source,
  required MappedTransport transport,
  required int port,
  required int lifetime,
}) async {
  final packet = ByteData(12)
    ..setUint8(1, transport.pmpOpcode)
    ..setUint16(4, port)
    ..setUint32(8, lifetime);
  final reply = await _gatewayRequest(
    gateway,
    source,
    packet.buffer.asUint8List(),
    (data) =>
        data.length == 16 &&
        data[0] == 0 &&
        data[1] == (128 | transport.pmpOpcode) &&
        ByteData.sublistView(data).getUint16(8) == port,
  );
  final parsed = ByteData.sublistView(reply);
  _checkResult('NAT-PMP', parsed.getUint16(2));
  final assignedPort = parsed.getUint16(10);
  final grantedLifetime = parsed.getUint32(12);
  _checkLeaseResponse(assignedPort, grantedLifetime, lifetime);
  return (port: assignedPort, lifetime: grantedLifetime);
}

Future<({InternetAddress address, int port, int lifetime})> _pcpMap({
  required InternetAddress gateway,
  required InternetAddress source,
  required MappedTransport transport,
  required int port,
  required int lifetime,
  required Uint8List nonce,
  int externalPort = 0,
  InternetAddress? externalAddress,
}) async {
  final packet = Uint8List(60);
  final header = ByteData.sublistView(packet)
    ..setUint8(0, 2)
    ..setUint8(1, 1)
    ..setUint32(4, lifetime)
    ..setUint8(36, transport.number)
    ..setUint16(40, port)
    ..setUint16(42, externalPort);
  packet.setRange(8, 24, _pcpAddress(source));
  packet.setRange(24, 36, nonce);
  if (externalAddress != null) {
    packet.setRange(44, 60, _pcpAddress(externalAddress));
  }
  final reply = await _gatewayRequest(gateway, source, packet, (data) {
    if (data.length < 24 || data[1] != 129) return false;
    if (data[3] != 0) return true;
    if (data[0] != header.getUint8(0) ||
        data.length < 60 ||
        data[36] != transport.number ||
        ByteData.sublistView(data).getUint16(40) != port) {
      return false;
    }
    for (var index = 0; index < nonce.length; index++) {
      if (data[24 + index] != nonce[index]) return false;
    }
    return true;
  });
  _checkResult('PCP', reply[3]);
  final parsed = ByteData.sublistView(reply);
  final assigned = parsed.getUint16(42);
  final grantedLifetime = parsed.getUint32(4);
  _checkLeaseResponse(assigned, grantedLifetime, lifetime);
  return (
    address: _fromPcpAddress(reply.sublist(44, 60)),
    port: assigned,
    lifetime: grantedLifetime,
  );
}

Uint8List _pcpAddress(InternetAddress address) =>
    address.type == InternetAddressType.IPv6
    ? address.rawAddress
    : Uint8List.fromList([
        ...List.filled(10, 0),
        255,
        255,
        ...address.rawAddress,
      ]);

InternetAddress _fromPcpAddress(Uint8List bytes) {
  if (bytes.take(10).every((byte) => byte == 0) &&
      bytes[10] == 255 &&
      bytes[11] == 255) {
    return InternetAddress.fromRawAddress(bytes.sublist(12));
  }
  return InternetAddress.fromRawAddress(bytes, type: InternetAddressType.IPv6);
}

void _checkResult(String protocol, int result) {
  if (result != 0) {
    throw SocketException(
      diagnosticToken('gatewayProtocolError', [protocol, result.toString()]),
    );
  }
}

void _checkLeaseResponse(int port, int granted, int requested) {
  if (requested == 0 ? granted != 0 : port == 0 || granted == 0) {
    throw const FormatException('diagnostic.invalidGatewayLease');
  }
}

Future<Uint8List> _gatewayRequest(
  InternetAddress gateway,
  InternetAddress? source,
  Uint8List packet,
  bool Function(Uint8List) matches,
) async {
  final socket = await RawDatagramSocket.bind(
    source ?? InternetAddress.anyIPv4,
    0,
  );
  final response = Completer<Uint8List>();
  final subscription = socket.listen((event) {
    if (event != RawSocketEvent.read) return;
    Datagram? datagram;
    while ((datagram = socket.receive()) != null) {
      final received = datagram!;
      if (!response.isCompleted &&
          received.address == gateway &&
          received.port == 5351 &&
          matches(received.data)) {
        response.complete(received.data);
      }
    }
  }, onError: response.completeError);
  try {
    for (final wait in [400, 800, 1600]) {
      if (socket.send(packet, gateway, 5351) != packet.length) {
        throw const SocketException('diagnostic.gatewayRequestIncomplete');
      }
      try {
        return await response.future.timeout(Duration(milliseconds: wait));
      } on TimeoutException {
        if (response.isCompleted) return await response.future;
      }
    }
    throw const SocketException('diagnostic.gatewayNoResponse');
  } finally {
    socket.close();
    await subscription.cancel();
  }
}

Future<void> checkPcpGateway(
  InternetAddress gateway,
  InternetAddress source,
) async {
  _validateGateway(gateway, source);
  final packet = Uint8List(24)..[0] = 2;
  packet.setRange(8, 24, _pcpAddress(source));
  final response = await _gatewayRequest(
    gateway,
    source,
    packet,
    (data) => data.length >= 24 && data[1] == 128,
  );
  _checkResult('PCP ANNOUNCE', response[3]);
  if (response[0] != 2) {
    throw const FormatException('diagnostic.pcpV2NotConfirmed');
  }
}
