import 'dart:io';
import 'dart:typed_data';

import 'package:nat_tester/stun.dart';
import 'package:test/test.dart';

void main() {
  test('hairpin scope does not send lifetime or padding requests', () async {
    final address = InternetAddress.loopbackIPv4;
    final server = await RawDatagramSocket.bind(address, 0);
    addTearDown(server.close);
    final requests = <Map<int, Uint8List>>[];
    final subscription = server.listen((event) {
      if (event != RawSocketEvent.read) return;
      final request = server.receive()!;
      requests.add(_attributes(request.data));
      server.send(
        _response(request.data, {
          0x0001: _address(request.address, request.port),
        }),
        request.address,
        request.port,
      );
    });
    addTearDown(subscription.cancel);

    final report = await NatDetector.fromUri(
      'stun:${address.address}:${server.port}',
    ).detect(scope: NatProbeScope.hairpin);

    expect(report.reachability, NatReachability.reachable);
    expect(report.hairpinning, NatProbeStatus.unsupported);
    expect(requests, hasLength(1));
    expect(requests.single.keys, isNot(contains(anyOf(0x0026, 0x0027))));
  });

  for (final address in [
    InternetAddress.loopbackIPv4,
    InternetAddress.loopbackIPv6,
  ]) {
    test(
      'UDP Binding, validation and extensions on ${address.type.name}',
      () async {
        final server = await RawDatagramSocket.bind(address, 0);
        addTearDown(server.close);
        final unexpectedSource = await RawDatagramSocket.bind(address, 0);
        addTearDown(unexpectedSource.close);
        final sentRequests = <Map<int, Uint8List>>[];
        final subscription = server.listen((event) {
          if (event != RawSocketEvent.read) return;
          final request = server.receive()!;
          final attributes = _attributes(request.data);
          sentRequests.add(attributes);
          final responsePort = attributes[0x0027];
          final destination = responsePort == null
              ? request.port
              : ByteData.sublistView(responsePort).getUint16(0);

          final plain = _address(request.address, request.port);
          final xor = _address(
            request.address,
            request.port,
            mask: request.data,
          );
          final origin = _address(address, server.port);
          final answer = _response(request.data, {
            0x0001: plain,
            0x0020: xor,
            0x802b: origin,
            if (attributes.containsKey(0x0026)) 0x0026: Uint8List(8),
          });

          if (sentRequests.length == 1) {
            final wrongMapping = _address(
              request.address,
              9,
              mask: request.data,
            );
            final forged = _response(request.data, {0x0020: wrongMapping});
            unexpectedSource.send(forged, request.address, destination);
            final wrongTransaction = Uint8List.fromList(forged);
            wrongTransaction[8] ^= 1;
            server.send(wrongTransaction, request.address, destination);
            final truncated = Uint8List.sublistView(
              forged,
              0,
              forged.length - 1,
            );
            server.send(truncated, request.address, destination);
            final badFingerprint = _response(request.data, {
              0x0020: wrongMapping,
              0x8028: Uint8List(4),
            });
            server.send(badFingerprint, request.address, destination);
          }

          server.send(answer, request.address, destination);
        });
        addTearDown(subscription.cancel);

        final host = address.type == InternetAddressType.IPv6
            ? '[${address.address}]'
            : address.address;
        final report = await NatDetector.fromUri(
          'stun:$host:${server.port}',
          localIp: address.address,
          addressType: address.type,
          maxRetransmissions: 0,
          initialRto: const Duration(milliseconds: 300),
          fragmentPaddingBytes: 24,
          software: 'nat-test',
        ).detect();

        expect(report.reachability, NatReachability.reachable);
        expect(report.mappedAddress, report.localAddress);
        expect(report.isNatted, isFalse);
        expect(report.algDetected, isFalse);
        expect(report.mappingBehavior, NatMappingBehavior.unsupported);
        expect(report.filteringBehavior, NatFilteringBehavior.unsupported);
        expect(
          report.serverCapabilities.responseOrigin,
          NatCapabilitySupport.supported,
        );
        expect(
          report.serverCapabilities.responsePort,
          NatCapabilitySupport.supported,
        );
        expect(
          report.serverCapabilities.padding,
          NatCapabilitySupport.supported,
        );
        expect(report.fragmentHandling, NatProbeStatus.yes);
        expect(sentRequests.first.keys, [0x8022, 0x8028]);
        expect(sentRequests.first[0x8022], 'nat-test'.codeUnits);
        expect(sentRequests.last[0x0026], hasLength(24));
      },
    );
  }

  test(
    'sampling keeps the local mapping while changing UDP payload size',
    () async {
      final address = InternetAddress.loopbackIPv4;
      final server = await RawDatagramSocket.bind(address, 0);
      addTearDown(server.close);
      final subscription = server.listen((event) {
        if (event != RawSocketEvent.read) return;
        final request = server.receive()!;
        final answer = _response(request.data, {
          0x0020: _address(request.address, request.port, mask: request.data),
        });
        server.send(answer, request.address, request.port);
      });
      addTearDown(subscription.cancel);

      final session = await StunSamplingSession.open(
        'stun:127.0.0.1:${server.port}',
      );
      addTearDown(session.close);
      final small = await session.probe();
      final padded = await session.probe(padding: 1200, attempts: 1);

      expect(small.firstAttemptRtt, isNotNull);
      expect(padded.succeeded, isTrue);
      expect(padded.mapping, small.mapping);
      expect(padded.sentBytes - small.sentBytes, 1204);
      expect(padded.receivedBytes, 32);
    },
  );

  test('UDP retries keep the transaction ID and report a timeout', () async {
    final address = InternetAddress.loopbackIPv4;
    final server = await RawDatagramSocket.bind(address, 0);
    addTearDown(server.close);
    final requests = <Uint8List>[];
    final subscription = server.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? packet;
      while ((packet = server.receive()) != null) {
        requests.add(packet!.data);
      }
    });
    addTearDown(subscription.cancel);

    final report = await NatDetector.fromUri(
      '${address.address}:${server.port}',
      initialRto: const Duration(milliseconds: 50),
      maxRetransmissions: 1,
      includeFingerprint: false,
    ).detect();

    expect(report.reachability, NatReachability.undetermined);
    expect(requests, hasLength(2));
    expect(requests.first, hasLength(20));
    expect(requests.last, requests.first);
  });
}

Map<int, Uint8List> _attributes(Uint8List bytes) {
  final result = <int, Uint8List>{};
  final data = ByteData.sublistView(bytes);
  for (var offset = 20; offset < bytes.length;) {
    final type = data.getUint16(offset);
    final size = data.getUint16(offset + 2);
    result[type] = Uint8List.sublistView(bytes, offset + 4, offset + 4 + size);
    offset += 4 + ((size + 3) ~/ 4) * 4;
  }
  return result;
}

Uint8List _address(InternetAddress ip, int port, {Uint8List? mask}) {
  final raw = ip.rawAddress;
  final address = Uint8List(4 + raw.length);
  final data = ByteData.sublistView(address)
    ..setUint16(0, raw.length == 4 ? 1 : 2)
    ..setUint16(2, port);
  address.setRange(4, address.length, raw);
  if (mask != null) {
    data.setUint16(2, port ^ 0x2112);
    for (var i = 4; i < address.length; i++) {
      address[i] ^= mask[i];
    }
  }
  return address;
}

Uint8List _response(Uint8List request, Map<int, Uint8List> attributes) {
  final body = BytesBuilder();
  for (final attribute in attributes.entries) {
    final value = attribute.value;
    final header = ByteData(4)
      ..setUint16(0, attribute.key)
      ..setUint16(2, value.length);
    body
      ..add(header.buffer.asUint8List())
      ..add(value)
      ..add(Uint8List((4 - value.length % 4) % 4));
  }
  final bytes = Uint8List(20 + body.length)
    ..setRange(0, 20, request)
    ..setRange(20, 20 + body.length, body.toBytes());
  ByteData.sublistView(bytes)
    ..setUint16(0, 0x0101)
    ..setUint16(2, body.length);
  return bytes;
}
