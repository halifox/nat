import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

typedef StunEndpoint = ({InternetAddress address, int port});

const stunCookie = 0x2112a442;
const stunHeaderSize = 20;
const _fingerprintType = 0x8028;
final _random = Random.secure();

enum StunIntegrity {
  sha1(0x0008, 20, 'MESSAGE-INTEGRITY'),
  sha256(0x001c, 32, 'MESSAGE-INTEGRITY-SHA256');

  const StunIntegrity(this.attribute, this.size, this.label);
  final int attribute;
  final int size;
  final String label;

  List<int> digest(List<int> key, List<int> bytes) => crypto.Hmac(
    this == StunIntegrity.sha1 ? crypto.sha1 : crypto.sha256,
    key,
  ).convert(bytes).bytes;
}

class StunShortTermCredentials {
  StunShortTermCredentials(this.username, String password, this.integrity)
    : _key = utf8.encode(password) {
    final asciiProfile = RegExp(r'^[ -~]+$');
    if (!asciiProfile.hasMatch(username) ||
        !asciiProfile.hasMatch(password) ||
        username.length >= 509 ||
        password.length > 1024) {
      throw const FormatException('短期凭据需要可打印 ASCII，用户名最多 508 字节，密码最多 1024 字节。');
    }
  }

  final String username;
  final StunIntegrity integrity;
  final List<int> _key;
}

class StunIntegrityException implements Exception {
  const StunIntegrityException(this.message);
  final String message;

  @override
  String toString() => message;
}

String hexBytes(Iterable<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(' ');

Uint8List decodeHex(String input) {
  final compact = input.replaceAll(RegExp(r'\s'), '');
  if (compact.length.isOdd ||
      compact.isEmpty ||
      !RegExp(r'^[\da-fA-F]+$').hasMatch(compact)) {
    throw const FormatException('请输入完整的十六进制字节。');
  }
  return Uint8List.fromList([
    for (var i = 0; i < compact.length; i += 2)
      int.parse(compact.substring(i, i + 2), radix: 16),
  ]);
}

String endpointText(StunEndpoint endpoint) {
  final ip = endpoint.address.address;
  return endpoint.address.type == InternetAddressType.IPv6
      ? '[$ip]:${endpoint.port}'
      : '$ip:${endpoint.port}';
}

class StunAttribute {
  const StunAttribute(this.type, this.bytes);

  final int type;
  final Uint8List bytes;

  String get name =>
      const {
        0x0001: 'MAPPED-ADDRESS',
        0x0003: 'CHANGE-REQUEST',
        0x0006: 'USERNAME',
        0x0008: 'MESSAGE-INTEGRITY',
        0x0009: 'ERROR-CODE',
        0x000a: 'UNKNOWN-ATTRIBUTES',
        0x000c: 'CHANNEL-NUMBER',
        0x000d: 'LIFETIME',
        0x0012: 'XOR-PEER-ADDRESS',
        0x0013: 'DATA',
        0x0014: 'REALM',
        0x0015: 'NONCE',
        0x0016: 'XOR-RELAYED-ADDRESS',
        0x0019: 'REQUESTED-TRANSPORT',
        0x001c: 'MESSAGE-INTEGRITY-SHA256',
        0x0020: 'XOR-MAPPED-ADDRESS',
        0x0024: 'PRIORITY',
        0x0025: 'USE-CANDIDATE',
        0x0026: 'PADDING',
        0x0027: 'RESPONSE-PORT',
        0x8022: 'SOFTWARE',
        0x8023: 'ALTERNATE-SERVER',
        _fingerprintType: 'FINGERPRINT',
        0x8029: 'ICE-CONTROLLED',
        0x802a: 'ICE-CONTROLLING',
        0x802b: 'RESPONSE-ORIGIN',
        0x802c: 'OTHER-ADDRESS',
      }[type] ??
      '0x${type.toRadixString(16).padLeft(4, '0')}';

  bool get sensitive =>
      const {0x0006, 0x0008, 0x0013, 0x0014, 0x0015, 0x001c}.contains(type);
}

class StunMessage {
  StunMessage._(
    this.type,
    this.modern,
    this.transaction,
    this.attributes,
    this._wire,
  );

  factory StunMessage.decode(Uint8List bytes) {
    final frameSize = stunFrameSize(bytes);
    if (frameSize != bytes.length) {
      throw const FormatException('STUN 报文长度与报头不符。');
    }
    final data = ByteData.sublistView(bytes);
    final modern = data.getUint32(4) == stunCookie;
    final attributes = <StunAttribute>[];
    for (var offset = stunHeaderSize; offset < bytes.length;) {
      final type = data.getUint16(offset);
      final length = data.getUint16(offset + 2);
      final end = offset + 4 + length;
      final next = (end + 3) & ~3;
      if (next > bytes.length) {
        throw const FormatException('STUN 属性超出报文长度。');
      }
      if (type == _fingerprintType &&
          (length != 4 ||
              next != bytes.length ||
              data.getUint32(offset + 4) != _fingerprint(bytes, offset))) {
        throw const FormatException('FINGERPRINT 校验失败。');
      }
      attributes.add(
        StunAttribute(type, Uint8List.fromList(bytes.sublist(offset + 4, end))),
      );
      offset = next;
    }
    return StunMessage._(
      data.getUint16(0),
      modern,
      Uint8List.fromList(bytes.sublist(modern ? 8 : 4, stunHeaderSize)),
      List.unmodifiable(attributes),
      Uint8List.fromList(bytes),
    );
  }

  final int type;
  final bool modern;
  final Uint8List transaction;
  final List<StunAttribute> attributes;
  final Uint8List _wire;

  void verifyIntegrity(StunShortTermCredentials credentials) {
    final integrity = credentials.integrity;
    var cursor = stunHeaderSize;
    StunAttribute? actual;
    var integrityOffset = 0;
    for (final item in attributes) {
      if (item.type == integrity.attribute && actual == null) {
        actual = item;
        integrityOffset = cursor;
      } else if (item.type == StunIntegrity.sha1.attribute ||
          item.type == StunIntegrity.sha256.attribute ||
          (actual != null && item.type != _fingerprintType)) {
        throw const StunIntegrityException('完整性属性重复、算法不匹配或后续属性未受保护。');
      }
      cursor += 4 + ((item.bytes.length + 3) & ~3);
    }
    if (actual == null || actual.bytes.length != integrity.size) {
      throw StunIntegrityException('响应缺少有效的 ${integrity.label} 属性。');
    }
    if (!stunIntegrityMatches(
      _wire,
      integrityOffset,
      integrity,
      credentials._key,
      actual.bytes,
    )) {
      throw StunIntegrityException('${integrity.label} 校验失败。');
    }
  }

  bool get bindingSuccess => type == 0x0101;
  bool get bindingError => type == 0x0111;
  int get messageClass => ((type >> 7) & 2) | ((type >> 4) & 1);
  int get method =>
      ((type & 0x3e00) >> 2) | ((type & 0x00e0) >> 1) | (type & 0xf);

  StunAttribute? attribute(int type) {
    for (final attribute in attributes) {
      if (attribute.type == type) return attribute;
    }
    return null;
  }

  int? get errorCode {
    final value = attribute(0x0009)?.bytes;
    if (value == null || value.length < 4) return null;
    return (value[2] & 7) * 100 + value[3];
  }

  String? get errorReason {
    final value = attribute(0x0009)?.bytes;
    if (value == null || value.length < 4) return null;
    return utf8.decode(value.sublist(4), allowMalformed: true);
  }

  StunEndpoint? get mapped => address(0x0020) ?? address(0x0001);

  StunEndpoint? address(int type) {
    if (!const {
      0x0001,
      0x0004,
      0x0005,
      0x0012,
      0x0016,
      0x0020,
      0x8023,
      0x802b,
      0x802c,
    }.contains(type)) {
      return null;
    }
    final value = attribute(type)?.bytes;
    if (value == null || value.length < 4) return null;
    final size = switch (value[1]) {
      1 => 4,
      2 => 16,
      _ => 0,
    };
    if (size == 0 || value.length != size + 4) return null;
    final xor = const {0x0012, 0x0016, 0x0020}.contains(type);
    if (xor && !modern) return null;
    final ip = Uint8List.fromList(value.sublist(4));
    if (xor) {
      final cookie = ByteData(4)..setUint32(0, stunCookie);
      final mask = [...cookie.buffer.asUint8List(), ...transaction];
      for (var i = 0; i < ip.length; i++) {
        ip[i] ^= mask[i];
      }
    }
    return (
      address: InternetAddress.fromRawAddress(ip),
      port:
          ByteData.sublistView(value).getUint16(2) ^
          (xor ? stunCookie >> 16 : 0),
    );
  }

  bool answers(StunMessage request) =>
      (bindingSuccess || bindingError) &&
      modern == request.modern &&
      hexBytes(transaction) == hexBytes(request.transaction);

  String summary() => [
    '类型 0x${type.toRadixString(16).padLeft(4, '0')} · 方法 0x${method.toRadixString(16)}',
    '类别 ${const ['请求', '指示', '成功响应', '错误响应'][messageClass]}',
    '格式 ${modern ? 'RFC 5389 / 8489' : '旧式兼容格式'}',
    '事务 ID ${hexBytes(transaction)}',
    for (final attribute in attributes)
      '${attribute.name} (${attribute.bytes.length} B)  '
          '${attribute.sensitive ? '已隐藏' : _attributeValue(attribute)}',
  ].join('\n');

  String _attributeValue(StunAttribute attribute) {
    final endpoint = address(attribute.type);
    if (endpoint != null) return endpointText(endpoint);
    if (attribute.type == 0x0009) return '$errorCode ${errorReason ?? ''}';
    if (attribute.type == 0x8022) {
      return utf8.decode(attribute.bytes, allowMalformed: true);
    }
    return hexBytes(attribute.bytes.take(64));
  }
}

String inspectProtocolPacket(Uint8List bytes) {
  if (bytes.length >= 4) {
    final data = ByteData.sublistView(bytes);
    final channel = data.getUint16(0);
    if (channel >= 0x4000 && channel <= 0x4fff) {
      final length = data.getUint16(2);
      final size = 4 + length;
      if (bytes.length != size && bytes.length != (size + 3) & ~3) {
        throw const FormatException('TURN ChannelData 长度与报头不符。');
      }
      return 'TURN ChannelData\n信道 0x${channel.toRadixString(16)}'
          '\n数据 $length 字节（内容已隐藏）'
          '\n填充 ${bytes.length - size} 字节';
    }
  }
  return StunMessage.decode(bytes).summary();
}

int stunFrameSize(Uint8List header) {
  if (header.length < stunHeaderSize) {
    throw const FormatException('STUN 报头少于 20 字节。');
  }
  final type = ByteData.sublistView(header).getUint16(0);
  final length = ByteData.sublistView(header).getUint16(2);
  return stunFrameLength(type, length) ??
      (throw const FormatException('STUN 报头格式无效。'));
}

int? stunFrameLength(int type, int bodyLength) =>
    type & 0xc000 == 0 && bodyLength % 4 == 0
    ? stunHeaderSize + bodyLength
    : null;

Uint8List encodeStunXorAddress(StunEndpoint endpoint, Uint8List transaction) {
  final address = endpoint.address.rawAddress;
  final attribute = Uint8List(address.length + 4);
  final data = ByteData.sublistView(attribute)
    ..setUint8(1, address.length == 4 ? 1 : 2)
    ..setUint16(2, endpoint.port ^ (stunCookie >>> 16));
  final mask = ByteData(4)..setUint32(0, stunCookie);
  final bytes = [...mask.buffer.asUint8List(), ...transaction];
  for (var i = 0; i < address.length; i++) {
    data.setUint8(4 + i, address[i] ^ bytes[i]);
  }
  return attribute;
}

Uint8List bindingRequest({
  bool legacy = false,
  bool fingerprint = true,
  String? software,
  bool changeIp = false,
  bool changePort = false,
  StunShortTermCredentials? credentials,
}) {
  if (legacy && credentials != null) {
    throw const FormatException('短期凭据需要现代 STUN 格式。');
  }
  final attrs = <int, List<int>>{
    if (software != null && software.isNotEmpty) 0x8022: utf8.encode(software),
    if (changeIp || changePort)
      0x0003: [0, 0, 0, (changeIp ? 4 : 0) | (changePort ? 2 : 0)],
    if (credentials != null) ...{0x0006: utf8.encode(credentials.username)},
  };
  if ((attrs[0x8022]?.length ?? 0) > 127) {
    throw const FormatException('SOFTWARE 最多使用 127 个 UTF-8 字节。');
  }
  return encodeStunMessage(
    0x0001,
    attrs,
    legacy: legacy,
    fingerprint: fingerprint && !legacy,
    integrity: credentials?.integrity ?? StunIntegrity.sha1,
    integrityKey: credentials?._key,
  );
}

Uint8List encodeStunMessage(
  int type,
  Map<int, List<int>> attributes, {
  bool legacy = false,
  bool fingerprint = false,
  Uint8List? transaction,
  StunIntegrity integrity = StunIntegrity.sha1,
  List<int>? integrityKey,
}) {
  final attrs = <int, List<int>>{
    ...attributes,
    if (integrityKey != null) integrity.attribute: Uint8List(integrity.size),
    if (fingerprint) _fingerprintType: Uint8List(4),
  };
  final length = attrs.values.fold<int>(
    0,
    (n, value) => n + 4 + ((value.length + 3) & ~3),
  );
  if (length + stunHeaderSize > 65507) {
    throw const FormatException('STUN 请求超过 UDP 报文大小限制。');
  }
  final transactionOffset = legacy ? 4 : 8;
  if (transaction != null &&
      transaction.length != stunHeaderSize - transactionOffset) {
    throw const FormatException('STUN 事务 ID 长度无效。');
  }
  final packet = Uint8List(stunHeaderSize + length);
  final data = ByteData.sublistView(packet)
    ..setUint16(0, type)
    ..setUint16(2, length);
  if (!legacy) data.setUint32(4, stunCookie);
  for (var i = transactionOffset; i < stunHeaderSize; i++) {
    packet[i] = transaction?[i - transactionOffset] ?? _random.nextInt(256);
  }
  var offset = stunHeaderSize;
  for (final attr in attrs.entries) {
    data
      ..setUint16(offset, attr.key)
      ..setUint16(offset + 2, attr.value.length);
    packet.setRange(offset + 4, offset + 4 + attr.value.length, attr.value);
    if (integrityKey != null && attr.key == integrity.attribute) {
      final digest = stunIntegrityDigest(
        packet,
        offset,
        integrity,
        integrityKey,
      );
      packet.setRange(offset + 4, offset + 4 + digest.length, digest);
    }
    if (attr.key == _fingerprintType) {
      data.setUint32(offset + 4, _fingerprint(packet, offset));
    }
    offset += 4 + ((attr.value.length + 3) & ~3);
  }
  return packet;
}

List<int> stunIntegrityDigest(
  Uint8List bytes,
  int offset,
  StunIntegrity integrity,
  List<int> key,
) {
  final input = Uint8List.fromList(bytes.sublist(0, offset));
  // The HMAC covers bytes before the attribute with the header length set
  // as though the message ends at the end of the integrity attribute.
  ByteData.sublistView(
    input,
  ).setUint16(2, offset + 4 + integrity.size - stunHeaderSize);
  return integrity.digest(key, input);
}

int _fingerprint(Uint8List bytes, int end) {
  var crc = 0xffffffff;
  for (var i = 0; i < end; i++) {
    crc ^= bytes[i];
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc >>> 1) ^ (crc.isOdd ? 0xedb88320 : 0);
    }
  }
  return crc ^ 0xffffffff ^ 0x5354554e;
}

bool stunIntegrityMatches(
  Uint8List bytes,
  int offset,
  StunIntegrity integrity,
  List<int> key,
  Uint8List actual,
) {
  if (actual.length != integrity.size) return false;
  final expected = stunIntegrityDigest(bytes, offset, integrity, key);
  var mismatch = 0;
  for (var i = 0; i < expected.length; i++) {
    mismatch |= actual[i] ^ expected[i];
  }
  return mismatch == 0;
}
