import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import '../protocol/stun_message.dart';

const stunBindingRequestType = 0x0001;
const _headerSize = stunHeaderSize;

const stunMappedAddressType = 0x0001;
const stunChangeRequestType = 0x0003;
const _unknownAttributes = 0x000a;
const stunXorMappedAddressType = 0x0020;
const stunPaddingAttribute = 0x0026;
const stunResponsePortType = 0x0027;
const stunSoftwareType = 0x8022;
const stunResponseOriginType = 0x802b;
const stunOtherAddressType = 0x802c;

final stunRandom = Random.secure();

Uint8List stunUnsignedAttribute(int value, {bool port = false}) {
  final bytes = Uint8List(4);
  final data = ByteData.sublistView(bytes);
  if (port) {
    data.setUint16(0, value);
  } else {
    data.setUint32(0, value);
  }
  return bytes;
}

int stunAlignedSize(int length) => (length + 3) & ~3;

class StunTransactionRequest {
  StunTransactionRequest(
    Map<int, Uint8List> attributes, {
    required bool fingerprint,
    int type = stunBindingRequestType,
    Uint8List? transaction,
    Uint8List? integrityKey,
  }) : bytes = encodeStunMessage(
         type,
         attributes,
         fingerprint: fingerprint,
         transaction: transaction,
         integrityKey: integrityKey,
       );

  final Uint8List bytes;

  bool matches(Uint8List reply) {
    if (reply.length < _headerSize) return false;
    for (var i = 4; i < _headerSize; i++) {
      if (bytes[i] != reply[i]) return false;
    }
    return true;
  }
}

class StunDatagramReply {
  StunDatagramReply(this.source, this.wire, this.message);

  static StunDatagramReply? decode(Datagram datagram) {
    try {
      final message = StunMessage.decode(datagram.data);
      if (!message.modern) return null;
      return StunDatagramReply(
        (address: datagram.address, port: datagram.port),
        datagram.data,
        message,
      );
    } on FormatException {
      return null;
    }
  }

  final StunEndpoint source;
  final Uint8List wire;
  final StunMessage message;

  int get type => message.type;
  bool get success => message.messageClass == 2;
  int? get errorCode => message.errorCode;

  Uint8List? attribute(int type) => message.attribute(type)?.bytes;
  bool has(int type) => message.attribute(type) != null;

  bool rejects(int attribute) {
    if (success || errorCode != 420) return false;
    final unknown = this.attribute(_unknownAttributes);
    if (unknown == null || unknown.isEmpty) return true;
    final data = ByteData.sublistView(unknown);
    for (var i = 0; i + 1 < unknown.length; i += 2) {
      if (data.getUint16(i) == attribute) return true;
    }
    return false;
  }

  StunEndpoint? get mapped => message.mapped;

  StunEndpoint? address(int attribute) => message.address(attribute);
}

String newProbeToken() =>
    base64Url.encode(List<int>.generate(18, (_) => stunRandom.nextInt(256)));
