import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'stun_message.dart';

class StunUdpChannel {
  StunUdpChannel(this.socket) {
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
      onDone: () => done?.call(),
    );
  }

  final RawDatagramSocket socket;
  late final StreamSubscription<RawSocketEvent> _subscription;
  void Function(Datagram)? receive;
  void Function(Object, StackTrace)? fail;

  int get port => socket.port;
  StunEndpoint get local => (address: socket.address, port: socket.port);
  void Function()? done;

  void send(Uint8List packet, StunEndpoint target) {
    if (socket.send(packet, target.address, target.port) != packet.length) {
      throw const SocketException('diagnostic.stunUdpSendFailed');
    }
  }

  Future<void> close() async {
    socket.close();
    await _subscription.cancel();
  }
}
