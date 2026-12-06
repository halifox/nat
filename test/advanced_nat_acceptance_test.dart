import 'dart:async';
import 'dart:convert';

import 'dart:io';
import 'dart:typed_data';

import 'package:nat_tester/advanced/gateway_mapping.dart';
import 'package:nat_tester/advanced/upnp_gateway.dart';
import 'package:nat_tester/stun.dart';
import 'package:test/test.dart';

const _publicAddress = '203.0.113.41';
const _localPort = 30423;
const _externalPort = 41584;

Future<InternetAddress?> _privateLocalAddress() async =>
    (await NetworkInterface.list(type: InternetAddressType.IPv4))
        .expand((interface) => interface.addresses)
        .where(isPrivateIpv4)
        .firstOrNull;

void main() {
  test(
    'PCP validates the nonce and removes the same mapping with lifetime zero',
    () async {
      final local = await _privateLocalAddress();
      if (local == null) {
        markTestSkipped(
          'A private local IPv4 address is required for the isolated fixture.',
        );
        return;
      }
      final gateway = await RawDatagramSocket.bind(local, 5351);
      final requests = <Uint8List>[];
      final subscription = gateway.listen((event) {
        if (event != RawSocketEvent.read) return;
        Datagram? incoming;
        while ((incoming = gateway.receive()) != null) {
          final request = incoming!;
          final data = request.data;
          requests.add(Uint8List.fromList(data));
          final reply = Uint8List.fromList(data);
          reply[1] |= 128;
          reply.fillRange(8, 24, 0);
          if (reply.length == 60) {
            final values = ByteData.sublistView(reply)
              ..setUint16(42, _externalPort);
            final deleting = values.getUint32(4) == 0;
            reply.setRange(44, 60, [
              0,
              0,
              0,
              0,
              0,
              0,
              0,
              0,
              0,
              0,
              255,
              255,
              203,
              0,
              113,
              41,
            ]);
            if (!deleting) {
              final wrongNonce = Uint8List.fromList(reply)..[24] ^= 1;
              ByteData.sublistView(wrongNonce).setUint16(42, 60000);
              gateway.send(wrongNonce, request.address, request.port);
            }
          }
          gateway.send(reply, request.address, request.port);
        }
      });
      addTearDown(() async {
        gateway.close();
        await subscription.cancel();
      });

      await checkPcpGateway(local, local);
      final lease = await createPcpLease(
        gateway: local,
        source: local,
        localPort: _localPort,
        transport: MappedTransport.udp,
        duration: const Duration(seconds: 30),
      );
      expect(lease.externalAddress.address, _publicAddress);
      expect(lease.internalPort, _localPort);
      expect(lease.externalPort, _externalPort);
      expect(lease.duration, const Duration(seconds: 30));
      await lease.remove();

      expect(requests, hasLength(3));
      final [announce, create, remove] = requests;
      expect(announce.sublist(0, 8), [2, 0, 0, 0, 0, 0, 0, 0]);
      expect(create.sublist(8, 24), [
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        255,
        255,
        ...local.rawAddress,
      ]);
      expect(create[36], 17);
      expect(remove.sublist(24, 36), create.sublist(24, 36));
      expect(ByteData.sublistView(remove).getUint32(4), 0);
      expect(ByteData.sublistView(remove).getUint16(40), _localPort);
      expect(ByteData.sublistView(remove).getUint16(42), _externalPort);
    },
  );

  test(
    'NAT-PMP obtains the public address and deletes the specific TCP mapping',
    () async {
      final local = await _privateLocalAddress();
      if (local == null) {
        markTestSkipped(
          'A private local IPv4 address is required for the isolated fixture.',
        );
        return;
      }
      final gateway = await RawDatagramSocket.bind(local, 5351);
      final requests = <Uint8List>[];
      final subscription = gateway.listen((event) {
        if (event != RawSocketEvent.read) return;
        Datagram? incoming;
        while ((incoming = gateway.receive()) != null) {
          final request = incoming!;
          final data = request.data;
          requests.add(Uint8List.fromList(data));
          final response = data[1] == 0
              ? Uint8List.fromList([0, 128, 0, 0, 0, 0, 0, 1, 203, 0, 113, 41])
              : (ByteData(16)
                      ..setUint8(1, 130)
                      ..setUint32(4, 1)
                      ..setUint16(8, ByteData.sublistView(data).getUint16(4))
                      ..setUint16(10, _externalPort)
                      ..setUint32(12, ByteData.sublistView(data).getUint32(8)))
                    .buffer
                    .asUint8List();
          gateway.send(response, request.address, request.port);
        }
      });
      addTearDown(() async {
        gateway.close();
        await subscription.cancel();
      });

      final lease = await createNatPmpLease(
        gateway: local,
        source: local,
        localPort: _localPort,
        transport: MappedTransport.tcp,
        duration: const Duration(seconds: 30),
      );
      expect(lease.externalAddress.address, _publicAddress);
      expect(lease.internalPort, _localPort);
      expect(lease.externalPort, _externalPort);
      await lease.remove();

      expect(requests.map((request) => request[1]), [0, 2, 2]);
      expect(ByteData.sublistView(requests[1]).getUint32(8), 30);
      expect(ByteData.sublistView(requests[2]).getUint16(4), _localPort);
      expect(ByteData.sublistView(requests[2]).getUint16(6), 0);
      expect(ByteData.sublistView(requests[2]).getUint32(8), 0);
    },
  );

  test('UPnP verifies a finite lease before removing its own mapping', () async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    final interface = interfaces
        .where((interface) => interface.addresses.any(isPrivateIpv4))
        .firstOrNull;
    if (interface == null) {
      markTestSkipped('A private local IPv4 interface is required for SSDP.');
      return;
    }
    final local = interface.addresses.firstWhere(isPrivateIpv4);
    final http = await HttpServer.bind(local, 0);
    addTearDown(() => http.close(force: true));
    final discovered = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      1900,
      reuseAddress: true,
      reusePort: true,
    );
    final responseSocket = await RawDatagramSocket.bind(local, 0);
    addTearDown(responseSocket.close);
    addTearDown(discovered.close);
    discovered.joinMulticast(InternetAddress('239.255.255.250'), interface);
    final control = <String>[];
    const service = 'urn:schemas-upnp-org:service:WANIPConnection:1';
    final udp = discovered.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? incoming;
      while ((incoming = discovered.receive()) != null) {
        final packet = incoming!;
        final message = ascii.decode(packet.data, allowInvalid: true);
        if (packet.address != local || !message.startsWith('M-SEARCH')) {
          continue;
        }
        responseSocket.send(
          ascii.encode(
            'HTTP/1.1 200 OK\r\nLOCATION: http://${local.address}:${http.port}/root.xml\r\n\r\n',
          ),
          packet.address,
          packet.port,
        );
      }
    });
    addTearDown(udp.cancel);

    String? ownership;
    final subscription = http.listen((request) async {
      final response = request.response;
      response.headers.contentType = ContentType('text', 'xml');
      if (request.uri.path == '/root.xml') {
        response.write(
          '<root><device><serviceList><service>'
          '<serviceType>$service</serviceType><controlURL>/control</controlURL>'
          '</service></serviceList></device></root>',
        );
        await response.close();
        return;
      }
      final header = request.headers.value('soapaction')!;
      final action = header.substring(
        header.indexOf('#') + 1,
        header.length - 1,
      );
      final body = await utf8.decoder.bind(request).join();
      control.add(action);
      final args = switch (action) {
        'GetExternalIPAddress' =>
          '<NewExternalIPAddress>$_publicAddress</NewExternalIPAddress>',
        'GetSpecificPortMappingEntry' when ownership != null =>
          '<NewPortMappingDescription>$ownership</NewPortMappingDescription>'
              '<NewInternalClient>${local.address}</NewInternalClient>'
              '<NewInternalPort>$_localPort</NewInternalPort>'
              '<NewLeaseDuration>30</NewLeaseDuration>',
        _ => '',
      };

      if (action == 'GetSpecificPortMappingEntry' && ownership == null) {
        response.statusCode = 500;
        response.write('<error><errorCode>714</errorCode></error>');
      } else {
        if (action == 'AddPortMapping') {
          ownership = RegExp(
            '<NewPortMappingDescription>([^<]+)</NewPortMappingDescription>',
          ).firstMatch(body)![1];
          expect(body, contains('<NewLeaseDuration>30</NewLeaseDuration>'));
        } else if (action == 'DeletePortMapping') {
          ownership = null;
        }
        response.write(
          '<${action}Response xmlns="$service">$args</${action}Response>',
        );
      }
      await response.close();
    });
    addTearDown(subscription.cancel);

    final gateway = await UpnpGateway.discover(gateway: local, source: local);
    final lease = await gateway.createLease(
      localPort: _localPort,
      transport: MappedTransport.tcp,
      duration: const Duration(seconds: 30),
    );
    expect(lease.externalAddress.address, _publicAddress);
    expect(lease.externalPort, _localPort);
    expect(ownership, isNotNull);
    final originalOwner = ownership;
    ownership = 'different-client';
    await expectLater(lease.remove(), throwsA(isA<SocketException>()));
    expect(ownership, 'different-client');
    ownership = originalOwner;
    await lease.remove();
    expect(ownership, isNull);
    expect(control, [
      'GetExternalIPAddress',
      'GetSpecificPortMappingEntry',
      'AddPortMapping',
      'GetSpecificPortMappingEntry',
      'GetSpecificPortMappingEntry',
      'GetSpecificPortMappingEntry',
      'DeletePortMapping',
    ]);
  });

  test('Hairpin succeeds when both endpoints must send first', () async {
    final loopback = InternetAddress.loopbackIPv4;
    final server = await RawDatagramSocket.bind(loopback, 0);
    addTearDown(server.close);
    final firstMapping = await RawDatagramSocket.bind(loopback, 0);
    addTearDown(firstMapping.close);
    final secondMapping = await RawDatagramSocket.bind(loopback, 0);
    addTearDown(secondMapping.close);
    final mappings = [firstMapping, secondMapping];
    final clients = <int>[];
    final opened = <int>{};
    var filtered = 0;

    server.listen((event) {
      if (event != RawSocketEvent.read) return;
      final request = server.receive()!;
      if (!clients.contains(request.port)) clients.add(request.port);
      final index = clients.indexOf(request.port);
      final response = _bindingReply(request, loopback, server.port);
      ByteData.sublistView(response).setUint16(26, mappings[index].port);
      server.send(response, loopback, request.port);
    });
    for (var index = 0; index < mappings.length; index++) {
      final mapped = mappings[index];
      final other = 1 - index;
      mapped.listen((event) {
        if (event != RawSocketEvent.read) return;
        Datagram? incoming;
        while ((incoming = mapped.receive()) != null) {
          final packet = incoming!;
          if (clients.length != 2 || packet.port != clients[other]) continue;
          opened.add(other);
          if (!opened.contains(index)) {
            filtered++;
            continue;
          }
          mappings[other].send(packet.data, loopback, clients[index]);
        }
      });
    }

    final logs = <String>[];
    final report = await NatDetector.fromUri(
      'stun:127.0.0.1:${server.port}',
      requestTimeout: const Duration(milliseconds: 350),
      onLog: logs.add,
    ).detect();
    expect(filtered, greaterThan(0));
    expect(report.hairpinning, NatProbeStatus.yes);
    expect(logs, contains('natTwoWayHairpin'));
  });

  for (final fixtureMode in _FixtureMode.values) {
    test(
      'RFC 5780 filtering requires confirmed evidence for ${fixtureMode.name}',
      () async {
        final local = await _privateLocalAddress();
        if (local == null) {
          markTestSkipped(
            'Distinct local IPv4 addresses are required for this fixture.',
          );
          return;
        }
        final fixture = await _BehaviorFixture.open(local, mode: fixtureMode);
        addTearDown(fixture.close);
        final report = await NatDetector.fromUri(
          'stun:127.0.0.1:${fixture.port}',
          localIp: '127.0.0.1',
          maxRetransmissions: 0,
          initialRto: const Duration(milliseconds: 120),
          responseTimeoutMultiplier: 1,
          fragmentPaddingBytes: 0,
        ).detect();
        expect(report.reachability, NatReachability.reachable);
        expect(report.mappingBehavior, NatMappingBehavior.endpointIndependent);
        expect(report.filteringBehavior, switch (fixtureMode) {
          _FixtureMode.open => NatFilteringBehavior.endpointIndependent,
          _FixtureMode.address => NatFilteringBehavior.addressDependent,
          _FixtureMode.endpoint => NatFilteringBehavior.addressAndPortDependent,
          _FixtureMode.noAlternateSupport => NatFilteringBehavior.undetermined,
        });
        expect(
          report.serverCapabilities.changeRequest,
          fixtureMode == _FixtureMode.noAlternateSupport
              ? NatCapabilitySupport.unknown
              : NatCapabilitySupport.supported,
        );
      },
    );
  }
}

enum _FixtureMode { open, address, endpoint, noAlternateSupport }

class _BehaviorFixture {
  _BehaviorFixture(this._sockets, this._listeners);

  static Future<_BehaviorFixture> open(
    InternetAddress otherAddress, {
    required _FixtureMode mode,
  }) async {
    final primary = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final sockets = [primary];
    try {
      final otherSamePort = await RawDatagramSocket.bind(
        otherAddress,
        primary.port,
      );
      sockets.add(otherSamePort);
      final other = await RawDatagramSocket.bind(otherAddress, 0);
      sockets.add(other);
      final sameIpOtherPort = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        other.port,
      );
      sockets.add(sameIpOtherPort);
      final permitted = <int, Set<RawDatagramSocket>>{};
      final listeners = [
        for (final socket in sockets)
          socket.listen((event) {
            if (event != RawSocketEvent.read) return;
            Datagram? incoming;
            while ((incoming = socket.receive()) != null) {
              final request = incoming!;
              final flags = _getChangeRequest(request.data);
              final outgoing = permitted.putIfAbsent(request.port, () => {});
              outgoing.add(socket);
              final sender = switch (flags) {
                6 => other,
                2 => sameIpOtherPort,
                _ => socket,
              };
              final allowed = switch (mode) {
                _FixtureMode.open => true,
                _FixtureMode.address => outgoing.any(
                  (target) => target.address == sender.address,
                ),
                _FixtureMode.endpoint => outgoing.contains(sender),
                _FixtureMode.noAlternateSupport => flags == null,
              };
              if (!allowed) continue;
              sender.send(
                _bindingReply(request, other.address, other.port),
                request.address,
                request.port,
              );
            }
          }),
      ];
      return _BehaviorFixture(sockets, listeners);
    } on Object {
      for (final socket in sockets) {
        socket.close();
      }
      rethrow;
    }
  }

  final List<RawDatagramSocket> _sockets;
  final List<StreamSubscription<RawSocketEvent>> _listeners;
  int get port => _sockets.first.port;

  Future<void> close() async {
    for (final socket in _sockets) {
      socket.close();
    }
    for (final listener in _listeners) {
      await listener.cancel();
    }
  }
}

int? _getChangeRequest(Uint8List request) {
  final data = ByteData.sublistView(request);
  for (var offset = 20; offset + 4 <= data.lengthInBytes;) {
    final kind = data.getUint16(offset);
    final size = data.getUint16(offset + 2);
    if (kind == 3 && size == 4) return data.getUint32(offset + 4);
    offset += 4 + ((size + 3) ~/ 4) * 4;
  }
  return null;
}

Uint8List _bindingReply(
  Datagram request,
  InternetAddress other,
  int otherPort,
) {
  final response = Uint8List(44)..setRange(4, 20, request.data, 4);
  final data = ByteData.sublistView(response)
    ..setUint16(0, 0x0101)
    ..setUint16(2, 24)
    ..setUint16(20, 0x0001)
    ..setUint16(22, 8)
    ..setUint8(25, 1)
    ..setUint16(26, request.port)
    ..setUint16(32, 0x802c)
    ..setUint16(34, 8)
    ..setUint8(37, 1)
    ..setUint16(38, otherPort);
  response
    ..setRange(28, 32, request.address.rawAddress)
    ..setRange(40, 44, other.rawAddress);
  assert(data.lengthInBytes == 44);
  return response;
}
