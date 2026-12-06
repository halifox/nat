part of '../stun.dart';

class _UdpChannel {
  _UdpChannel(this.socket) {
    _subscription = socket.listen(
      (event) {
        if (event != RawSocketEvent.read) return;
        Datagram? datagram;
        while ((datagram = socket.receive()) != null) {
          receive?.call(datagram!);
        }
      },
      onError: (Object error, StackTrace stack) {
        fail?.call(error, stack);
      },
    );
  }

  final RawDatagramSocket socket;
  late final StreamSubscription<RawSocketEvent> _subscription;
  void Function(Datagram)? receive;
  void Function(Object, StackTrace)? fail;

  int get port => socket.port;

  void send(Uint8List packet, StunEndpoint target) {
    if (socket.send(packet, target.address, target.port) != packet.length) {
      throw const SocketException('无法发送 STUN UDP 请求。');
    }
  }

  Future<void> close() async {
    socket.close();
    await _subscription.cancel();
  }
}
