part of '../stun.dart';

const _bindingRequest = 0x0001;
const _magicCookie = 0x2112a442;
const _headerSize = 20;

const _mappedAddress = 0x0001;
const _changeRequest = 0x0003;
const _errorCode = 0x0009;
const _unknownAttributes = 0x000a;
const _xorMappedAddress = 0x0020;
const _padding = 0x0026;
const _responsePort = 0x0027;
const _software = 0x8022;
const _fingerprint = 0x8028;
const _responseOrigin = 0x802b;
const _otherAddress = 0x802c;

final _secureRandom = Random.secure();

Uint8List _unsignedAttribute(int value, {bool port = false}) {
  final bytes = Uint8List(4);
  final data = ByteData.sublistView(bytes);
  if (port) {
    data.setUint16(0, value);
  } else {
    data.setUint32(0, value);
  }
  return bytes;
}

int _alignedSize(int length) => (length + 3) & ~3;

int _stunFingerprint(Uint8List bytes, int end) {
  var crc = 0xffffffff;
  for (var i = 0; i < end; i++) {
    crc ^= bytes[i];
    for (var bit = 0; bit < 8; bit++) {
      final polynomial = crc.isOdd ? 0xedb88320 : 0;
      crc = (crc >>> 1) ^ polynomial;
    }
  }
  return crc ^ 0xffffffff ^ 0x5354554e;
}

class _StunRequest {
  _StunRequest(
    Map<int, Uint8List> attributes, {
    required bool fingerprint,
    int type = _bindingRequest,
    Uint8List? transaction,
    Uint8List? integrityKey,
  }) {
    if (integrityKey != null) {
      attributes = {...attributes, 0x0008: Uint8List(20)};
    }
    final length = attributes.values.fold<int>(
      fingerprint ? 8 : 0,
      (size, value) => size + 4 + _alignedSize(value.length),
    );
    // Stay within the ordinary UDP payload limit on both IPv4 and IPv6.
    if (length + _headerSize > 65507) {
      throw const FormatException('STUN 请求超过 UDP 报文大小限制。');
    }
    bytes = Uint8List(_headerSize + length);
    final data = ByteData.sublistView(bytes)
      ..setUint16(0, type)
      ..setUint16(2, length)
      ..setUint32(4, _magicCookie);
    for (var i = 8; i < _headerSize; i++) {
      bytes[i] = transaction?[i - 8] ?? _secureRandom.nextInt(256);
    }
    var offset = _headerSize;
    for (final entry in attributes.entries) {
      data
        ..setUint16(offset, entry.key)
        ..setUint16(offset + 2, entry.value.length);
      bytes.setRange(offset + 4, offset + 4 + entry.value.length, entry.value);
      if (entry.key == 0x0008 && integrityKey != null) {
        final digest = _messageIntegrity(bytes, offset, integrityKey);
        bytes.setRange(offset + 4, offset + 24, digest);
      }
      offset += 4 + _alignedSize(entry.value.length);
    }
    if (fingerprint) {
      data
        ..setUint16(offset, _fingerprint)
        ..setUint16(offset + 2, 4)
        ..setUint32(offset + 4, _stunFingerprint(bytes, offset));
    }
  }

  late final Uint8List bytes;

  bool matches(Uint8List reply) {
    if (reply.length < _headerSize) return false;
    for (var i = 4; i < _headerSize; i++) {
      if (bytes[i] != reply[i]) return false;
    }
    return true;
  }
}

class _StunReply {
  _StunReply(this.source, this._bytes, this._attributes, this.type);

  static _StunReply? decode(Datagram datagram) {
    final bytes = datagram.data;
    if (bytes.length < _headerSize) return null;
    final data = ByteData.sublistView(bytes);
    final type = data.getUint16(0);
    final length = data.getUint16(2);
    if ((type & 0xc000) != 0 ||
        data.getUint32(4) != _magicCookie ||
        length % 4 != 0 ||
        length + _headerSize != bytes.length) {
      return null;
    }

    final attributes = <int, Uint8List>{};
    var offset = _headerSize;
    while (offset < bytes.length) {
      final attributeType = data.getUint16(offset);
      final size = data.getUint16(offset + 2);
      final start = offset + 4;
      final next = start + _alignedSize(size);
      if (next > bytes.length) return null;
      if (attributeType == _fingerprint &&
          (size != 4 ||
              next != bytes.length ||
              data.getUint32(start) != _stunFingerprint(bytes, offset))) {
        return null;
      }
      attributes.putIfAbsent(
        attributeType,
        () => Uint8List.sublistView(bytes, start, start + size),
      );
      offset = next;
    }

    return _StunReply(
      (address: datagram.address, port: datagram.port),
      bytes,
      attributes,
      type,
    );
  }

  final StunEndpoint source;
  final Uint8List _bytes;
  final Map<int, Uint8List> _attributes;
  final int type;

  bool get success => type & 0x0110 == 0x0100;

  int? get errorCode {
    final value = _attributes[_errorCode];
    if (value == null || value.length < 4) return null;
    return (value[2] & 7) * 100 + value[3];
  }

  bool has(int attribute) => _attributes.containsKey(attribute);

  bool rejects(int attribute) {
    if (success || errorCode != 420) return false;
    final unknown = _attributes[_unknownAttributes];
    if (unknown == null || unknown.isEmpty) return true;
    final data = ByteData.sublistView(unknown);
    for (var i = 0; i + 1 < unknown.length; i += 2) {
      if (data.getUint16(i) == attribute) return true;
    }
    return false;
  }

  StunEndpoint? get mapped =>
      address(_xorMappedAddress) ?? address(_mappedAddress);

  StunEndpoint? address(int attribute) {
    final value = _attributes[attribute];
    if (value == null || value.length < 4) return null;
    final size = switch (value[1]) {
      1 => 4,
      2 => 16,
      _ => 0,
    };
    if (size == 0 || value.length != size + 4) return null;
    final xor =
        attribute == _xorMappedAddress ||
        attribute == 0x0012 ||
        attribute == 0x0016;
    final ip = Uint8List(size);
    for (var i = 0; i < size; i++) {
      ip[i] = value[4 + i] ^ (xor ? _bytes[4 + i] : 0);
    }
    final port =
        ByteData.sublistView(value).getUint16(2) ^
        (xor ? _magicCookie >>> 16 : 0);
    return (address: InternetAddress.fromRawAddress(ip), port: port);
  }
}
