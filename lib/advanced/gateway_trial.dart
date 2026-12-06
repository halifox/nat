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
      '网关分配 ${lease.externalAddress.address} 端口 ${lease.externalPort}，期限 ${lease.duration.inSeconds} 秒。',
    );
    await Future.any([
      stop.future,
      disposed.future,
    ]).timeout(const Duration(seconds: 15), onTimeout: () {});
  } finally {
    if (lease != null) {
      try {
        await lease.remove();
        onLog('网关确认删除临时映射。');
      } on Object catch (failure) {
        cleanupError = '$failure';
        onLog('未确认删除。原租约到期前可能继续存在：$failure');
      }
    }
    udp?.close();
    await tcp?.close();
    await listener?.cancel();
  }
  return {
    '网关': gateway.address,
    '协议': protocol.name,
    '传输': transport.name,
    '网关外部地址': lease.externalAddress.address,
    '映射端口': lease.externalPort,
    '本地监听端口': lease.internalPort,
    '实际租约秒数': lease.duration.inSeconds,
    '外部可达性': '本次仅检查网关租约，使用双端或受控入站工具另行验证。',
    '撤销': cleanupError ?? '网关已确认',
  };
}
