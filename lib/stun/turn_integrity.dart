part of '../stun.dart';

const _wordMask = 0xffffffff;

int _rotateWord(int word, int shift) =>
    ((word << shift) | ((word & _wordMask) >>> (32 - shift))) & _wordMask;

ByteData _hashBlocks(List<int> message, Endian order) {
  final bytes = Uint8List(((message.length + 9 + 63) ~/ 64) * 64)
    ..setRange(0, message.length, message)
    ..[message.length] = 0x80;
  return ByteData.sublistView(bytes)
    ..setUint64(bytes.length - 8, message.length * 8, order);
}

Uint8List _hashOutput(List<int> words, Endian order) {
  final data = ByteData(words.length * 4);
  for (final (index, word) in words.indexed) {
    data.setUint32(index * 4, word, order);
  }
  return data.buffer.asUint8List();
}

// RFC 1321. TURN's interoperable long-term credential derivation uses MD5.
final _md5Constants = List<int>.generate(
  64,
  (index) => (4294967296 * sin(index + 1).abs()).floor(),
);
const _md5Shifts = [
  [7, 12, 17, 22],
  [5, 9, 14, 20],
  [4, 11, 16, 23],
  [6, 10, 15, 21],
];

Uint8List _md5(List<int> message) {
  const order = Endian.little;
  final input = _hashBlocks(message, order);
  final h = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476];
  for (var block = 0; block < input.lengthInBytes; block += 64) {
    var [a, b, c, d] = h;
    for (var i = 0; i < 64; i++) {
      final round = i ~/ 16;
      final (function, word) = switch (round) {
        0 => ((b & c) | (~b & d), i),
        1 => ((d & b) | (~d & c), (5 * i + 1) % 16),
        2 => (b ^ c ^ d, (3 * i + 5) % 16),
        _ => (c ^ (b | ~d), (7 * i) % 16),
      };
      final sum =
          a +
          function +
          _md5Constants[i] +
          input.getUint32(block + word * 4, order);
      final next =
          (b + _rotateWord(sum & _wordMask, _md5Shifts[round][i % 4])) &
          _wordMask;
      (a, b, c, d) = (d, next, b, c);
    }
    for (final (i, word) in [a, b, c, d].indexed) {
      h[i] = (h[i] + word) & _wordMask;
    }
  }
  return _hashOutput(h, order);
}

// FIPS 180-4. SHA-1 is used only for TURN MESSAGE-INTEGRITY.
Uint8List _sha1(List<int> message) {
  const order = Endian.big;
  final input = _hashBlocks(message, order);
  final h = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0];
  final words = List<int>.filled(80, 0);
  for (var block = 0; block < input.lengthInBytes; block += 64) {
    for (var i = 0; i < 80; i++) {
      words[i] = i < 16
          ? input.getUint32(block + i * 4, order)
          : _rotateWord(
              words[i - 3] ^ words[i - 8] ^ words[i - 14] ^ words[i - 16],
              1,
            );
    }
    var [a, b, c, d, e] = h;
    for (var i = 0; i < 80; i++) {
      final (function, constant) = switch (i ~/ 20) {
        0 => ((b & c) | (~b & d), 0x5a827999),
        1 => (b ^ c ^ d, 0x6ed9eba1),
        2 => ((b & c) | (b & d) | (c & d), 0x8f1bbcdc),
        _ => (b ^ c ^ d, 0xca62c1d6),
      };
      final next =
          (_rotateWord(a, 5) + function + e + constant + words[i]) & _wordMask;
      (a, b, c, d, e) = (next, a, _rotateWord(b, 30), c, d);
    }
    for (final (i, word) in [a, b, c, d, e].indexed) {
      h[i] = (h[i] + word) & _wordMask;
    }
  }
  return _hashOutput(h, order);
}

Uint8List _messageIntegrity(Uint8List bytes, int offset, Uint8List key) {
  final prefix = Uint8List.fromList(bytes.sublist(0, offset));
  ByteData.sublistView(prefix).setUint16(2, offset + 24 - _headerSize);
  final inner = Uint8List(64 + prefix.length)
    ..setRange(64, 64 + prefix.length, prefix);
  final outer = Uint8List(84);
  for (var i = 0; i < 64; i++) {
    final value = i < key.length ? key[i] : 0;
    inner[i] = value ^ 0x36;
    outer[i] = value ^ 0x5c;
  }
  outer.setRange(64, 84, _sha1(inner));
  return _sha1(outer);
}

bool _validIntegrity(_StunReply reply, Uint8List key) {
  final integrity = reply._attributes[0x0008];
  if (integrity == null || integrity.length != 20) return false;
  final offset = integrity.offsetInBytes - reply._bytes.offsetInBytes - 4;
  final following = offset + 24;
  if (following != reply._bytes.length &&
      (following + 8 != reply._bytes.length ||
          ByteData.sublistView(reply._bytes).getUint16(following) !=
              _fingerprint)) {
    return false;
  }
  final expected = _messageIntegrity(reply._bytes, offset, key);
  var difference = 0;
  for (var i = 0; i < expected.length; i++) {
    difference |= expected[i] ^ integrity[i];
  }
  return difference == 0;
}
