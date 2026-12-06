import 'dart:io';

import 'stun_message.dart';
import 'stun_transport.dart';

Future<String> runStunLoopback(StunBindingClient client) async {
  final ip = InternetAddress.loopbackIPv4;
  final server = await RawDatagramSocket.bind(ip, 0);
  final subscription = server.listen((event) {
    if (event != RawSocketEvent.read) return;
    final packet = server.receive();
    if (packet == null) return;
    final request = StunMessage.decode(packet.data);
    if (!request.modern || request.type != 0x0001) return;
    final response = encodeStunMessage(0x0101, {
      0x0020: encodeStunXorAddress((
        address: packet.address,
        port: packet.port,
      ), request.transaction),
    }, transaction: request.transaction);
    server.send(response, packet.address, packet.port);
  });
  try {
    final result = await client.query(
      StunTarget(ip.address, server.port, StunTransport.udp),
      family: StunFamily.ipv4,
      sourceAddress: ip,
      timeout: const Duration(seconds: 2),
    );
    if (result.response.mapped != result.local) {
      throw StateError('diagnostic.loopbackMappingMismatch');
    }
    return 'diagnostic.stunLoopbackPassed\n${result.summary()}';
  } finally {
    await subscription.cancel();
    server.close();
  }
}
