import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'stun_datagram.dart';
import 'stun_stream.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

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
      throw const FormatException('diagnostic.missingStunTarget');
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
      _ => throw const FormatException('diagnostic.invalidStunUriTransport'),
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
      throw const FormatException('diagnostic.invalidStunAddress');
    }
    final port = uri.hasPort ? uri.port : fallbackPort;
    if (port < 1 || port > 65535) {
      throw const FormatException('diagnostic.invalidPortRange');
    }
    _checkSecureUriName(prefix, uri.host);
    return StunTarget(uri.host, port, transport);
  }

  static void _checkSecureUriName(String scheme, String host) {
    if (scheme == 'stuns' && InternetAddress.tryParse(host) != null) {
      throw const FormatException('diagnostic.stunsHostnameRequired');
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
    diagnosticToken('stunBindingTiming', [
      target.transport.label,
      (elapsed.inMicroseconds / 1000).toString(),
      transmissions.toString(),
    ]),
    diagnosticToken('stunLocalBindValue', [endpointText(local)]),
    diagnosticToken('stunResponseSourceValue', [endpointText(source)]),
    diagnosticToken('stunMappedEndpointValue', [
      response.mapped == null
          ? 'diagnostic.notProvided'
          : endpointText(response.mapped!),
    ]),
    if (certificate != null)
      diagnosticToken('stunCertificateValue', [certificate!]),
    if (integrity != null)
      diagnosticToken('stunIntegrityVerified', [integrity!.label]),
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
      throw const FormatException('diagnostic.invalidTimeoutOrRetries');
    }
    final bytes = requestBytes ?? bindingRequest(credentials: credentials);
    final request = StunMessage.decode(bytes);
    if (!request.modern && target.transport == StunTransport.dtls) {
      throw const FormatException('diagnostic.dtlsNeedsModernStun');
    }
    if (credentials != null) request.verifyIntegrity(credentials);
    bool answers(StunMessage message) {
      if (!message.answers(request)) return false;
      if (message.bindingSuccess && credentials != null) {
        message.verifyIntegrity(credentials);
      }
      return true;
    }

    if (request.type != 0x0001) {
      throw const FormatException('diagnostic.onlyBindingSupported');
    }
    final type = switch (family) {
      StunFamily.automatic => sourceAddress?.type ?? InternetAddressType.any,
      StunFamily.ipv4 => InternetAddressType.IPv4,
      StunFamily.ipv6 => InternetAddressType.IPv6,
    };
    if (sourceAddress != null &&
        type != InternetAddressType.any &&
        sourceAddress.type != type) {
      throw const FormatException('diagnostic.sourceFamilyMismatch');
    }
    trace?.call(diagnosticToken('stunResolvingHost', [target.host]));
    final addresses = await InternetAddress.lookup(
      target.host,
      type: type,
    ).timeout(timeout);
    if (addresses.isEmpty) {
      throw const SocketException('diagnostic.noStunAddressForFamily');
    }
    final destination = (address: addresses.first, port: target.port);
    trace?.call(diagnosticToken('stunSendingTo', [endpointText(destination)]));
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
      final channel = StunUdpChannel(
        await RawDatagramSocket.bind(bindAddress, sourcePort),
      );
      final local = channel.local;
      final response =
          Completer<({StunMessage message, StunEndpoint source})>();
      final expect = responseFrom ?? destination;
      channel.receive = (packet) {
        if (response.isCompleted) return;
        final source = (address: packet.address, port: packet.port);
        if (source != expect) return;
        observePacket(packet.data, local, source, outbound: false);
        try {
          final message = StunMessage.decode(packet.data);
          if (answers(message)) {
            response.complete((message: message, source: source));
          }
        } on FormatException catch (error) {
          trace?.call(
            diagnosticToken('stunInvalidResponseIgnored', [error.message]),
          );
        } on StunIntegrityException catch (error, stack) {
          response.completeError(error, stack);
        }
      };
      channel.fail = (error, stack) {
        if (!response.isCompleted) response.completeError(error, stack);
      };
      channel.done = () {
        if (!response.isCompleted) {
          response.completeError(
            const SocketException('diagnostic.udpSocketClosed'),
          );
        }
      };
      // Keep the underlying transaction observed even between retry timeouts.
      unawaited(response.future.then<void>((_) {}, onError: (Object _) {}));
      try {
        for (var attempt = 0; attempt <= retries; attempt++) {
          final remaining = timeout - clock.elapsed;
          if (remaining <= Duration.zero) break;
          final wait = attempt == retries
              ? remaining
              : Duration(milliseconds: 500 << attempt);
          channel.send(bytes, destination);
          observePacket(bytes, local, destination, outbound: true);
          trace?.call(
            diagnosticToken('stunUdpAttempt', [(attempt + 1).toString()]),
          );
          final received = await response.future
              .then<({StunMessage message, StunEndpoint source})?>(
                (value) => value,
              )
              .timeout(
                wait < remaining ? wait : remaining,
                onTimeout: () => null,
              );
          if (received != null) {
            trace?.call('diagnostic.stunMatchingResponse');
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
        throw TimeoutException('diagnostic.stunUdpResponseTimeout', timeout);
      } finally {
        channel.done = null;
        await channel.close();
      }
    }
    if (target.transport == StunTransport.dtls) {
      trace?.call('diagnostic.dtlsStartHandshake');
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
                trace?.call(
                  diagnosticToken('stunInvalidResponseIgnored', [
                    error.message,
                  ]),
                );
                return null;
              }
            })
            .firstWhere((message) => message != null && answers(message))
            .timeout(timeout);
        unawaited(received.then<void>((_) {}, onError: (Object _) {}));
        await channel.send(bytes);
        observePacket(bytes, local, destination, outbound: true);
        trace?.call('diagnostic.dtlsSendingBinding');
        final response = (await received)!;
        trace?.call('diagnostic.stunMatchingResponse');
        return StunBindingResult(
          target: target,
          local: local,
          source: destination,
          request: request,
          response: response,
          elapsed: clock.elapsed,
          transmissions: 1,
          certificate: diagnosticToken('dtlsHostVerified', [target.host]),
          integrity: response.bindingSuccess ? credentials?.integrity : null,
        );
      } finally {
        await channel.close();
      }
    }
    final tls = target.transport == StunTransport.tls;
    if (tls) trace?.call('diagnostic.tlsStartHandshake');
    final connection = await connectStunStream(
      destination.address,
      destination.port,
      sourceAddress: sourceAddress,
      sourcePort: sourcePort,
      timeout: timeout,
      tlsHostname: tls ? target.host : null,
      tlsContext: tlsContext,
    );
    try {
      final local = (address: connection.address, port: connection.port);
      final remote = (
        address: connection.remoteAddress,
        port: connection.remotePort,
      );
      trace?.call('diagnostic.stunConnectionEstablished');
      connection.add(bytes);
      await connection.flush().timeout(timeout);
      observePacket(bytes, local, remote, outbound: true);
      final response = await _readBinding(
        connection,
        answers,
        (payload) => observePacket(payload, local, remote, outbound: false),
      ).timeout(timeout);
      trace?.call('diagnostic.stunMatchingResponse');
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
    final buffer = StunStreamBuffer();
    await for (final chunk in socket) {
      buffer.add(chunk);
      while (buffer.length >= stunHeaderSize) {
        final size = stunFrameLength(buffer.uint16(0), buffer.uint16(2));
        if (size == null) {
          throw const FormatException('diagnostic.invalidStunHeader');
        }
        if (buffer.length < size) break;
        final packet = buffer.take(size);
        observe(packet);
        final response = StunMessage.decode(packet);
        if (answers(response)) return response;
      }
    }
    throw const SocketException('diagnostic.connectionClosedBeforeBinding');
  }
}
