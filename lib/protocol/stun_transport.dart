import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../stun.dart' show StunEndpoint;
import 'dtls_socket.dart';
import 'stun_capture.dart';
import 'stun_message.dart';

enum StunTransport {
  udp('UDP'),
  tcp('TCP'),
  tls('TLS'),
  dtls('DTLS');

  const StunTransport(this.label);
  final String label;
}

enum StunFamily { automatic, ipv4, ipv6 }

typedef StunTrace = void Function(String message);

class StunTarget {
  const StunTarget(this.host, this.port, this.transport);

  factory StunTarget.parse(String input, StunTransport? selected) {
    final value = input.trim();
    final separator = value.indexOf(':');
    final prefix = separator < 0
        ? ''
        : value.substring(0, separator).toLowerCase();
    final hasScheme = prefix == 'stun' || prefix == 'stuns';
    var endpoint = hasScheme ? value.substring(separator + 1) : value;
    if (endpoint.startsWith('//')) endpoint = endpoint.substring(2);
    if (endpoint.isEmpty || endpoint.contains(RegExp(r'[\s/#@]'))) {
      throw const FormatException('请输入 STUN 主机、IP 或 URI。');
    }
    final queryIndex = endpoint.indexOf('?');
    final query = queryIndex < 0
        ? const <String, String>{}
        : Uri.splitQueryString(endpoint.substring(queryIndex + 1));
    if (queryIndex >= 0) endpoint = endpoint.substring(0, queryIndex);
    final uriTransport = switch (query['transport']?.toLowerCase()) {
      'udp' => prefix == 'stuns' ? StunTransport.dtls : StunTransport.udp,
      'tcp' => prefix == 'stuns' ? StunTransport.tls : StunTransport.tcp,
      null => null,
      _ => throw const FormatException('URI 的传输方式只支持 udp 或 tcp。'),
    };
    final transport =
        selected ??
        uriTransport ??
        (prefix == 'stuns' ? StunTransport.tls : StunTransport.udp);
    // An explicit matrix selection is allowed to override the URI default.
    final fallbackPort = switch (transport) {
      StunTransport.tls || StunTransport.dtls => 5349,
      _ => 3478,
    };
    if (InternetAddress.tryParse(endpoint) case final address?) {
      _checkSecureUriName(prefix, address.address);
      return StunTarget(address.address, fallbackPort, transport);
    }
    final uri = Uri.tryParse('stun://$endpoint');
    if (uri == null || uri.host.isEmpty || uri.path.isNotEmpty) {
      throw const FormatException('STUN 地址格式无效。IPv6 带端口时请加方括号。');
    }
    final port = uri.hasPort ? uri.port : fallbackPort;
    if (port < 1 || port > 65535) {
      throw const FormatException('端口范围为 1 至 65535。');
    }
    _checkSecureUriName(prefix, uri.host);
    return StunTarget(uri.host, port, transport);
  }

  static void _checkSecureUriName(String scheme, String host) {
    if (scheme == 'stuns' && InternetAddress.tryParse(host) != null) {
      throw const FormatException('stuns: URI 必须使用 DNS 主机名。');
    }
  }

  final String host;
  final int port;
  final StunTransport transport;
}

class StunBindingResult {
  const StunBindingResult({
    required this.target,
    required this.local,
    required this.source,
    required this.request,
    required this.response,
    required this.elapsed,
    required this.transmissions,
    this.certificate,
    this.integrity,
  });

  final StunTarget target;
  final StunEndpoint local;
  final StunEndpoint source;
  final StunMessage request;
  final StunMessage response;
  final Duration elapsed;
  final int transmissions;
  final String? certificate;
  final StunIntegrity? integrity;

  String summary() => [
    '${target.transport.label} · 总耗时 ${elapsed.inMicroseconds / 1000} ms · 发送 $transmissions 次',
    '本地绑定 ${endpointText(local)}',
    '响应来源 ${endpointText(source)}',
    '外部映射 ${response.mapped == null ? '未提供' : endpointText(response.mapped!)}',
    if (certificate != null) '证书 $certificate',
    if (integrity != null) '${integrity!.label} 已验证',
    response.summary(),
  ].join('\n');
}

class StunBindingClient {
  const StunBindingClient({
    this.tlsContext,
    this.dtlsTrustedRootsPem = const [],
  });

  /// An optional trust context for private STUN deployments.
  final SecurityContext? tlsContext;

  /// Optional additional PEM trust anchors for DTLS deployments.
  final List<String> dtlsTrustedRootsPem;

  Future<StunBindingResult> query(
    StunTarget target, {
    StunFamily family = StunFamily.automatic,
    InternetAddress? sourceAddress,
    int sourcePort = 0,
    int retries = 2,
    Duration timeout = const Duration(seconds: 4),
    Uint8List? requestBytes,
    StunShortTermCredentials? credentials,
    StunEndpoint? responseFrom,
    StunTrace? trace,
    void Function(StunPacketObservation packet)? observe,
  }) async {
    if (timeout <= Duration.zero || retries < 0 || retries > 6) {
      throw const FormatException('超时或重试次数无效。');
    }
    final bytes = requestBytes ?? bindingRequest(credentials: credentials);
    final request = StunMessage.decode(bytes);
    if (!request.modern && target.transport == StunTransport.dtls) {
      throw const FormatException('DTLS 需要现代 STUN 格式。');
    }
    if (credentials != null) request.verifyIntegrity(credentials);
    bool answers(StunMessage message) {
      if (!message.answers(request)) return false;
      if (message.bindingSuccess && credentials != null) {
        message.verifyIntegrity(credentials);
      }
      return true;
    }

    if (request.type != 0x0001) throw const FormatException('只接受 Binding 请求。');
    final type = switch (family) {
      StunFamily.automatic => sourceAddress?.type ?? InternetAddressType.any,
      StunFamily.ipv4 => InternetAddressType.IPv4,
      StunFamily.ipv6 => InternetAddressType.IPv6,
    };
    if (sourceAddress != null &&
        type != InternetAddressType.any &&
        sourceAddress.type != type) {
      throw const FormatException('源 IP 与选择的地址族不一致。');
    }
    trace?.call('解析 ${target.host}');
    final addresses = await InternetAddress.lookup(
      target.host,
      type: type,
    ).timeout(timeout);
    if (addresses.isEmpty) throw const SocketException('未解析出该地址族的 STUN 服务器地址。');
    final destination = (address: addresses.first, port: target.port);
    trace?.call('目标 ${endpointText(destination)}');
    void observePacket(
      Uint8List payload,
      StunEndpoint local,
      StunEndpoint remote, {
      required bool outbound,
    }) {
      if (observe == null || credentials != null) return;
      observe(
        StunPacketObservation(
          when: DateTime.now(),
          bytes: Uint8List.fromList(payload),
          source: outbound ? local : remote,
          destination: outbound ? remote : local,
          transport: target.transport.label,
          outbound: outbound,
        ),
      );
    }

    final clock = Stopwatch()..start();
    if (target.transport == StunTransport.udp) {
      final bindAddress =
          sourceAddress ??
          (destination.address.type == InternetAddressType.IPv6
              ? InternetAddress.anyIPv6
              : InternetAddress.anyIPv4);
      final socket = await RawDatagramSocket.bind(bindAddress, sourcePort);
      final local = (address: socket.address, port: socket.port);
      final response =
          Completer<({StunMessage message, StunEndpoint source})>();
      final expect = responseFrom ?? destination;
      final subscription = socket.listen(
        (event) {
          if (event != RawSocketEvent.read || response.isCompleted) return;
          Datagram? datagram;
          while ((datagram = socket.receive()) != null) {
            final packet = datagram!;
            final source = (address: packet.address, port: packet.port);
            if (source != expect) continue;
            observePacket(packet.data, local, source, outbound: false);
            try {
              final message = StunMessage.decode(packet.data);
              if (!answers(message)) continue;
              response.complete((message: message, source: source));
              return;
            } on FormatException catch (error) {
              trace?.call('忽略格式错误的响应：${error.message}');
            } on StunIntegrityException catch (error, stack) {
              response.completeError(error, stack);
              return;
            }
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!response.isCompleted) response.completeError(error, stack);
        },
        onDone: () {
          if (!response.isCompleted) {
            response.completeError(const SocketException('UDP socket 已关闭。'));
          }
        },
      );
      // Keep the underlying transaction observed even between retry timeouts.
      unawaited(response.future.then<void>((_) {}, onError: (Object _) {}));
      try {
        for (var attempt = 0; attempt <= retries; attempt++) {
          final remaining = timeout - clock.elapsed;
          if (remaining <= Duration.zero) break;
          final wait = attempt == retries
              ? remaining
              : Duration(milliseconds: 500 << attempt);
          final sendSize = socket.send(
            bytes,
            destination.address,
            destination.port,
          );
          if (sendSize != bytes.length) {
            throw const SocketException('STUN UDP 请求发送失败。');
          }
          observePacket(bytes, local, destination, outbound: true);
          trace?.call('UDP 发送第 ${attempt + 1} 次');
          final received = await response.future
              .then<({StunMessage message, StunEndpoint source})?>(
                (value) => value,
              )
              .timeout(
                wait < remaining ? wait : remaining,
                onTimeout: () => null,
              );
          if (received != null) {
            trace?.call('收到匹配响应');
            return StunBindingResult(
              target: target,
              local: local,
              source: received.source,
              request: request,
              response: received.message,
              elapsed: clock.elapsed,
              transmissions: attempt + 1,
              integrity: received.message.bindingSuccess
                  ? credentials?.integrity
                  : null,
            );
          }
        }
        throw TimeoutException('未收到匹配的 STUN UDP 响应', timeout);
      } finally {
        await subscription.cancel();
        socket.close();
      }
    }
    if (target.transport == StunTransport.dtls) {
      trace?.call('开始 DTLS 握手，校验证书链及主机名');
      final channel = await VerifiedDtlsSocket.connect(
        address: destination.address,
        port: destination.port,
        hostname: target.host,
        sourceAddress: sourceAddress,
        sourcePort: sourcePort,
        timeout: timeout,
        trustedRootsPem: dtlsTrustedRootsPem,
      );
      try {
        final local = (address: channel.localAddress, port: channel.localPort);
        final received = channel.incoming
            .map((datagram) {
              observePacket(datagram.data, local, destination, outbound: false);
              try {
                return StunMessage.decode(datagram.data);
              } on FormatException catch (error) {
                trace?.call('忽略格式错误的响应：${error.message}');
                return null;
              }
            })
            .firstWhere((message) => message != null && answers(message))
            .timeout(timeout);
        unawaited(received.then<void>((_) {}, onError: (Object _) {}));
        await channel.send(bytes);
        observePacket(bytes, local, destination, outbound: true);
        trace?.call('DTLS 发送 Binding');
        final response = (await received)!;
        trace?.call('收到匹配响应');
        return StunBindingResult(
          target: target,
          local: local,
          source: destination,
          request: request,
          response: response,
          elapsed: clock.elapsed,
          transmissions: 1,
          certificate: '已校验 ${target.host}',
          integrity: response.bindingSuccess ? credentials?.integrity : null,
        );
      } finally {
        await channel.close();
      }
    }
    final raw = await Socket.connect(
      destination.address,
      destination.port,
      sourceAddress: sourceAddress,
      sourcePort: sourcePort,
      timeout: timeout,
    );
    Socket connection = raw;
    try {
      if (target.transport == StunTransport.tls) {
        trace?.call('开始 TLS 握手与证书校验');
        connection = await SecureSocket.secure(
          raw,
          host: target.host,
          context: tlsContext,
        ).timeout(timeout);
      }
      final local = (address: connection.address, port: connection.port);
      final remote = (
        address: connection.remoteAddress,
        port: connection.remotePort,
      );
      trace?.call('连接已建立，发送 Binding');
      connection.add(bytes);
      await connection.flush().timeout(timeout);
      observePacket(bytes, local, remote, outbound: true);
      final response = await _readBinding(
        connection,
        answers,
        (payload) => observePacket(payload, local, remote, outbound: false),
      ).timeout(timeout);
      trace?.call('收到匹配响应');
      return StunBindingResult(
        target: target,
        local: local,
        source: remote,
        request: request,
        response: response,
        elapsed: clock.elapsed,
        transmissions: 1,
        integrity: response.bindingSuccess ? credentials?.integrity : null,
        certificate: connection is SecureSocket
            ? connection.peerCertificate?.subject
            : null,
      );
    } finally {
      connection.destroy();
    }
  }

  Future<StunMessage> _readBinding(
    Socket socket,
    bool Function(StunMessage message) answers,
    void Function(Uint8List packet) observe,
  ) async {
    final bytes = <int>[];
    await for (final chunk in socket) {
      bytes.addAll(chunk);
      while (bytes.length >= stunHeaderSize) {
        final size = stunFrameSize(
          Uint8List.fromList(bytes.take(stunHeaderSize).toList()),
        );
        if (bytes.length < size) break;
        final packet = Uint8List.fromList(bytes.sublist(0, size));
        observe(packet);
        final response = StunMessage.decode(packet);
        bytes.removeRange(0, size);
        if (answers(response)) return response;
      }
    }
    throw const SocketException('连接在完整的 Binding 响应前关闭。');
  }
}
