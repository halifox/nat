import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'signaling_client.dart';

enum ProbeTransport { udp, tcp }

class ControlledProbeResult {
  const ControlledProbeResult({
    required this.localPort,
    required this.observation,
    required this.elapsed,
  });

  final int localPort;
  final ProbeObservation observation;
  final Duration? elapsed;
}

typedef _ProbeEvidence = ({int localPort, Duration? elapsed});

Future<ControlledProbeResult> runControlledProbe({
  required SignalingClient client,
  required PairingSession session,
  required Duration idle,
  required ProbeTransport transport,
  InternetAddress? bindAddress,
  int bindPort = 0,
  void Function(void Function())? onCancel,
}) async {
  final data = await client.probeTicket(
    session,
    idle.inMilliseconds,
    transport: transport.name,
  );
  final (:token, :host, :port) = data;
  final candidates = await InternetAddress.lookup(
    host,
  ).timeout(const Duration(seconds: 5));
  final destination = candidates.firstWhere(
    (address) => bindAddress == null || address.type == bindAddress.type,
    orElse: () => throw const SocketException('diagnostic.probeFamilyMismatch'),
  );
  final timeout = idle + const Duration(seconds: 5);
  final expected = ascii.encode(token);
  final evidence = switch (transport) {
    ProbeTransport.udp => await _udp(
      destination,
      port,
      expected,
      timeout,
      bindAddress,
      bindPort,
      onCancel,
    ),
    ProbeTransport.tcp => await _tcp(
      destination,
      port,
      expected,
      timeout,
      bindAddress,
      bindPort,
      onCancel,
    ),
  };
  return ControlledProbeResult(
    localPort: evidence.localPort,
    elapsed: evidence.elapsed,
    observation: await client.probeStatus(session, token),
  );
}

Future<_ProbeEvidence> _udp(
  InternetAddress destination,
  int port,
  List<int> expected,
  Duration timeout,
  InternetAddress? bindAddress,
  int bindPort,
  void Function(void Function())? onCancel,
) async {
  final local =
      bindAddress ??
      (destination.type == InternetAddressType.IPv6
          ? InternetAddress.anyIPv6
          : InternetAddress.anyIPv4);
  final socket = await RawDatagramSocket.bind(local, bindPort);
  final received = Completer<Duration?>();
  final clock = Stopwatch();
  final portUsed = socket.port;
  final subscription = socket.listen(
    (event) {
      if (received.isCompleted) return;
      if (event == RawSocketEvent.closed) received.complete(null);
      if (event != RawSocketEvent.read) return;
      Datagram? data;
      while ((data = socket.receive()) != null) {
        final packet = data!;
        if (packet.address != destination ||
            packet.port != port ||
            packet.data.length != expected.length) {
          continue;
        }
        var matches = true;
        for (var i = 0; i < expected.length; i++) {
          if (packet.data[i] != expected[i]) matches = false;
        }
        if (matches) {
          received.complete(clock.elapsed);
          return;
        }
      }
    },
    onError: (Object error, StackTrace stack) {
      if (!received.isCompleted) received.completeError(error, stack);
    },
  );
  try {
    onCancel?.call(() {
      if (!received.isCompleted) received.complete(null);
      socket.close();
    });
    if (received.isCompleted) return (localPort: portUsed, elapsed: null);
    clock.start();
    if (socket.send(expected, destination, port) != expected.length) {
      throw const SocketException('diagnostic.udpVerificationNotSent');
    }
    final elapsed = await received.future.timeout(
      timeout,
      onTimeout: () => null,
    );
    return (localPort: portUsed, elapsed: elapsed);
  } finally {
    socket.close();
    await subscription.cancel();
  }
}

Future<_ProbeEvidence> _tcp(
  InternetAddress destination,
  int port,
  List<int> expected,
  Duration timeout,
  InternetAddress? bindAddress,
  int bindPort,
  void Function(void Function())? onCancel,
) async {
  final socket = await Socket.connect(
    destination,
    port,
    sourceAddress: bindAddress,
    sourcePort: bindPort,
    timeout: const Duration(seconds: 5),
  );
  final received = Completer<Duration?>();
  final clock = Stopwatch();
  final portUsed = socket.port;
  var offset = 0;
  final subscription = socket.listen(
    (chunk) {
      if (received.isCompleted) return;
      if (offset + chunk.length > expected.length) {
        received.complete(null);
        return;
      }
      for (final value in chunk) {
        if (value != expected[offset++]) {
          received.complete(null);
          return;
        }
      }
      if (offset == expected.length) received.complete(clock.elapsed);
    },
    onDone: () {
      if (!received.isCompleted) received.complete(null);
    },
    onError: (Object error, StackTrace stack) {
      if (!received.isCompleted) received.completeError(error, stack);
    },
  );
  try {
    onCancel?.call(() {
      if (!received.isCompleted) received.complete(null);
      socket.destroy();
    });
    if (received.isCompleted) return (localPort: portUsed, elapsed: null);
    clock.start();
    socket.add(expected);
    final elapsed = await received.future.timeout(
      timeout,
      onTimeout: () => null,
    );
    return (localPort: portUsed, elapsed: elapsed);
  } finally {
    socket.destroy();
    await subscription.cancel();
  }
}
