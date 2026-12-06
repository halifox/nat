import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:io';

import 'gateway_mapping.dart';
import 'upnp_gateway.dart';

Future<Map<String, Object?>> runGatewayTrial({
  required InternetAddress gateway,
  required InternetAddress source,
  required MappedTransport transport,
  required GatewayProtocol protocol,
  required Completer<void> stop,
  required Completer<void> disposed,
  required void Function(String) onLog,
}) async {
  RawDatagramSocket? udp;
  ServerSocket? tcp;
  GatewayLease? lease;
  StreamSubscription<Object?>? listener;
  String? cleanupError;
  try {
    final int port;
    if (transport == MappedTransport.udp) {
      final socket = udp = await RawDatagramSocket.bind(source, 0);
      port = socket.port;
      listener = socket.listen((event) {
        if (event == RawSocketEvent.read) {
          while (socket.receive() != null) {}
        }
      });
    } else {
      final socket = tcp = await ServerSocket.bind(source, 0);
      port = socket.port;
      listener = socket.listen((connection) => connection.destroy());
    }
    if (disposed.isCompleted) return {};
    const duration = Duration(seconds: 30);
    lease = switch (protocol) {
      GatewayProtocol.pcp => await createPcpLease(
        gateway: gateway,
        source: source,
        localPort: port,
        transport: transport,
        duration: duration,
      ),
      GatewayProtocol.natPmp => await createNatPmpLease(
        gateway: gateway,
        source: source,
        localPort: port,
        transport: transport,
        duration: duration,
      ),
      GatewayProtocol.upnp => await (await UpnpGateway.discover(
        gateway: gateway,
        source: source,
      )).createLease(localPort: port, transport: transport, duration: duration),
    };
    onLog(
      diagnosticToken('gatewayMappingAllocated', [
        lease.externalAddress.address,
        lease.externalPort.toString(),
        lease.duration.inSeconds.toString(),
      ]),
    );
    await Future.any([
      stop.future,
      disposed.future,
    ]).timeout(const Duration(seconds: 15), onTimeout: () {});
  } finally {
    if (lease != null) {
      try {
        await lease.remove();
        onLog('diagnostic.temporaryMappingRemoved');
      } on Object catch (failure) {
        cleanupError = '$failure';
        onLog(
          diagnosticToken('gatewayRemovalUnconfirmed', [failure.toString()]),
        );
      }
    }
    udp?.close();
    await tcp?.close();
    await listener?.cancel();
  }
  return {
    'gateway': gateway.address,
    'protocol': protocol.name,
    'transport': transport.name,
    'externalAddress': lease.externalAddress.address,
    'mappedPort': lease.externalPort,
    'listeningPort': lease.internalPort,
    'leaseSeconds': lease.duration.inSeconds,
    'externalReachability': 'leaseOnly',
    'cleanup': cleanupError ?? 'gatewayCleanupConfirmed',
  };
}
