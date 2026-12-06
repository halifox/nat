import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

Future<Socket> connectStunStream(
  InternetAddress address,
  int port, {
  required Duration timeout,
  String? tlsHostname,
  SecurityContext? tlsContext,
  InternetAddress? sourceAddress,
  int sourcePort = 0,
}) async {
  final socket = await Socket.connect(
    address,
    port,
    timeout: timeout,
    sourceAddress: sourceAddress,
    sourcePort: sourcePort,
  );
  if (tlsHostname == null) return socket;
  try {
    final handshake = SecureSocket.secure(
      socket,
      host: tlsHostname,
      context: tlsContext,
    );
    return await handshake.timeout(
      timeout,
      onTimeout: () {
        unawaited(
          handshake.then<void>(
            (lateSocket) => lateSocket.destroy(),
            onError: (Object _, StackTrace _) {},
          ),
        );
        throw TimeoutException('diagnostic.tlsHandshakeTimeout', timeout);
      },
    );
  } catch (_) {
    socket.destroy();
    rethrow;
  }
}

/// Reassembles stream frames while leaving frame types and padding to the caller.
class StunStreamBuffer {
  Uint8List _bytes = Uint8List(0);
  int _offset = 0;

  int get length => _bytes.length - _offset;

  void add(Uint8List chunk) {
    _bytes = Uint8List(length + chunk.length)
      ..setRange(0, length, _bytes, _offset)
      ..setAll(length, chunk);
    _offset = 0;
  }

  int uint16(int offset) =>
      ByteData.sublistView(_bytes).getUint16(_offset + offset);

  Uint8List take(int size, {int? paddedSize}) {
    final frame = Uint8List.sublistView(_bytes, _offset, _offset + size);
    _offset += paddedSize ?? size;
    return frame;
  }
}
