import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'stun_message.dart' show StunEndpoint;

class StunPacketObservation {
  const StunPacketObservation({
    required this.when,
    required this.bytes,
    required this.source,
    required this.destination,
    required this.transport,
    required this.outbound,
  });

  final DateTime when;
  final Uint8List bytes;
  final StunEndpoint source;
  final StunEndpoint destination;
  final String transport;
  final bool outbound;
}

/// Classic PCAP containing Wireshark's exported upper-layer PDU link type.
Uint8List encodeStunCapture(List<StunPacketObservation> packets) {
  const maxCaptureSize = 131072;
  final header = ByteData(24)
    ..setUint32(0, 0xa1b2c3d4, Endian.little)
    ..setUint16(4, 2, Endian.little)
    ..setUint16(6, 4, Endian.little)
    ..setUint32(16, maxCaptureSize, Endian.little)
    ..setUint32(20, 252, Endian.little);
  final file = BytesBuilder(copy: false)..add(header.buffer.asUint8List());
  for (final packet in packets) {
    final capture = _exportedPdu(packet);
    final timestamp = packet.when.microsecondsSinceEpoch;
    final header = ByteData(16)
      ..setUint32(0, timestamp ~/ 1000000, Endian.little)
      ..setUint32(4, timestamp % 1000000, Endian.little)
      ..setUint32(8, capture.length, Endian.little)
      ..setUint32(12, capture.length, Endian.little);
    file
      ..add(header.buffer.asUint8List())
      ..add(capture);
  }
  return file.takeBytes();
}

Uint8List _exportedPdu(StunPacketObservation packet) {
  final builder = BytesBuilder(copy: false);
  void option(int code, List<int> value) {
    final header = ByteData(4)
      ..setUint16(0, code)
      ..setUint16(2, value.length);
    builder
      ..add(header.buffer.asUint8List())
      ..add(value)
      ..add(Uint8List((-value.length) & 3));
  }

  void address(InternetAddress address, int ipv4, int ipv6) {
    if (address == InternetAddress.anyIPv4 ||
        address == InternetAddress.anyIPv6) {
      return;
    }
    option(
      address.type == InternetAddressType.IPv4 ? ipv4 : ipv6,
      address.rawAddress,
    );
  }

  void number(int code, int value) {
    final integer = ByteData(4)..setUint32(0, value);
    option(code, integer.buffer.asUint8List());
  }

  final modern =
      packet.bytes.length >= 20 &&
      ByteData.sublistView(packet.bytes).getUint32(4) == 0x2112a442;
  option(12, ascii.encode(modern ? 'stun' : 'classicstun'));
  address(packet.source.address, 20, 22);
  address(packet.destination.address, 21, 23);
  number(24, packet.transport == 'TCP' || packet.transport == 'TLS' ? 2 : 3);
  number(25, packet.source.port);
  number(26, packet.destination.port);
  option(
    36,
    ascii.encode(
      'NAT Toolbox ${packet.transport} STUN application PDU '
      '${packet.outbound ? 'outbound' : 'inbound'}',
    ),
  );
  option(0, const []);
  builder.add(packet.bytes);
  return builder.takeBytes();
}
