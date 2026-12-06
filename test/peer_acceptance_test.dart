import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nat_tester/peer/controlled_probe.dart';
import 'package:nat_tester/peer/inbound_pair.dart';
import 'package:nat_tester/peer/signaling_client.dart';
import 'package:test/test.dart';

void main() {
  group('Independently paired inbound checks', () {
    for (final transport in ProbeTransport.values) {
      for (final address in [
        InternetAddress.loopbackIPv4,
        InternetAddress.loopbackIPv6,
      ]) {
        test('verifies ${transport.name} on ${address.type.name}', () async {
          final listener = await InboundListener.open(
            transport: transport,
            advertisedAddress: address,
            bindAddress: address,
          );
          addTearDown(listener.close);

          final invite = InboundInvite.parse(listener.invite.encode());
          expect(invite.transport, transport);
          expect(invite.address, address);
          expect(invite.port, listener.localPort);

          final (outbound, inbound) = await (
            verifyInboundInvite(invite),
            listener.observation,
          ).wait;

          expect(outbound, isNotNull);
          expect(outbound!.remoteAddress, address);
          expect(outbound.remotePort, listener.localPort);
          expect(outbound.elapsed, isNotNull);
          expect(inbound, isNotNull);
          expect(inbound!.remoteAddress, address);
          expect(inbound.remotePort, greaterThan(0));
        });
      }
    }

    test(
      'TCP rejects the wrong invitation ticket and accepts the real one',
      () async {
        final address = InternetAddress.loopbackIPv4;
        final listener = await InboundListener.open(
          transport: ProbeTransport.tcp,
          advertisedAddress: address,
          bindAddress: address,
        );
        addTearDown(listener.close);
        final forged = InboundInvite.parse(
          _alterInvite(listener.invite, (data) => data['ticket'] = 'x' * 32),
        );

        expect(await verifyInboundInvite(forged), isNull);
        expect(await verifyInboundInvite(listener.invite), isNotNull);
        expect(await listener.observation, isNotNull);
      },
    );

    test(
      'a UDP listener ignores unrelated datagrams and accepts its invite',
      () async {
        final address = InternetAddress.loopbackIPv4;
        final listener = await InboundListener.open(
          transport: ProbeTransport.udp,
          advertisedAddress: address,
          bindAddress: address,
        );
        addTearDown(listener.close);
        final sender = await RawDatagramSocket.bind(address, 0);
        addTearDown(sender.close);
        final ignored = utf8.encode('unrelated probe datagram');
        expect(
          sender.send(ignored, address, listener.localPort),
          ignored.length,
        );

        expect(await verifyInboundInvite(listener.invite), isNotNull);
        final observation = await listener.observation;
        expect(observation, isNotNull);
        expect(observation!.remotePort, isNot(sender.port));
      },
    );

    test('an expired invitation is rejected without network access', () async {
      final listener = await InboundListener.open(
        transport: ProbeTransport.udp,
        advertisedAddress: InternetAddress.loopbackIPv4,
        bindAddress: InternetAddress.loopbackIPv4,
      );
      addTearDown(listener.close);
      final expired = _alterInvite(listener.invite, (data) {
        data['expiration'] = DateTime.now()
            .subtract(const Duration(seconds: 1))
            .millisecondsSinceEpoch;
      });
      expect(() => InboundInvite.parse(expired), throwsFormatException);
    });

    test(
      'cancel and explicit close complete without consuming an invite',
      () async {
        final listener = await InboundListener.open(
          transport: ProbeTransport.udp,
          advertisedAddress: InternetAddress.loopbackIPv4,
          bindAddress: InternetAddress.loopbackIPv4,
        );
        addTearDown(listener.close);

        expect(
          await verifyInboundInvite(
            listener.invite,
            onCancel: (stop) => stop(),
          ),
          isNull,
        );
        await listener.close();
        expect(await listener.observation, isNull);
      },
    );
  });

  group('Controlled probe wire protocol', () {
    for (final transport in ProbeTransport.values) {
      test('proves a service echo over ${transport.name}', () async {
        final address = InternetAddress.loopbackIPv4;
        final router = await HttpServer.bind(address, 0);
        addTearDown(() => router.close(force: true));
        const ticket = 'controlled-test-ticket';
        final expected = ascii.encode(ticket);
        var observedPort = 0;
        final udpNode = transport == ProbeTransport.udp
            ? await RawDatagramSocket.bind(address, 0)
            : null;
        final tcpNode = transport == ProbeTransport.tcp
            ? await ServerSocket.bind(address, 0)
            : null;
        final nodePort = udpNode?.port ?? tcpNode!.port;
        addTearDown(() async {
          udpNode?.close();
          await tcpNode?.close();
        });
        udpNode?.listen((event) {
          if (event != RawSocketEvent.read) return;
          final message = udpNode.receive();
          if (message == null ||
              ascii.decode(message.data, allowInvalid: true) != ticket) {
            return;
          }
          observedPort = message.port;
          // A frame with the right length and source still needs the right token.
          udpNode.send(
            List<int>.filled(expected.length, 0),
            message.address,
            message.port,
          );
          udpNode.send(expected, message.address, message.port);
        });
        tcpNode?.listen((socket) async {
          try {
            final frame = <int>[];
            await for (final chunk in socket) {
              frame.addAll(chunk);
              if (frame.length >= expected.length) break;
            }
            if (ascii.decode(frame, allowInvalid: true) != ticket) return;
            observedPort = socket.remotePort;
            socket.add(expected.sublist(0, 4));
            await socket.flush();
            socket.add(expected.sublist(4));
            await socket.flush();
          } finally {
            socket.destroy();
          }
        });
        router.listen((request) async {
          final body = await utf8.decoder.bind(request).join();
          final response = request.response;
          switch ((request.method, request.uri.path)) {
            case ('POST', '/v1/sessions'):
              response.write(
                jsonEncode({
                  'id': 'probe-session',
                  'token': 'member',
                  'role': 'host',
                  'expiresAt': '2035-02-01T00:30:00Z',
                }),
              );
            case ('POST', '/v1/sessions/probe-session/probe-ticket'):
              final payload = jsonDecode(body) as Map;
              if (payload['transport'] != transport.name ||
                  payload['delayMs'] != 0) {
                response.statusCode = HttpStatus.badRequest;
                break;
              }
              response.write(
                jsonEncode({
                  'token': ticket,
                  'host': address.address,
                  'port': nodePort,
                }),
              );
            case (
              'GET',
              '/v1/sessions/probe-session/probe-ticket/controlled-test-ticket',
            ):
              response.write(
                jsonEncode({
                  'status': observedPort > 0 ? 'sent' : 'waiting',
                  'observedAddress': address.address,
                  'observedPort': observedPort,
                }),
              );
            default:
              response.statusCode = HttpStatus.notFound;
          }
          await response.close();
        });
        final client = SignalingClient('http://127.0.0.1:${router.port}');
        addTearDown(client.close);
        final session = await client.create();

        final result = await runControlledProbe(
          client: client,
          session: session,
          idle: Duration.zero,
          transport: transport,
          bindAddress: address,
        );

        expect(result.elapsed, isNotNull);
        expect(result.observation['status'], 'sent');
        expect(result.observation['observedPort'], result.localPort);
        expect(result.observation['observedAddress'], address.address);
      });
    }
  });

  group('Pair signaling client', () {
    test(
      'handles empty snapshots, sends bearer auth and parses a timed start',
      () async {
        final fixture = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => fixture.close(force: true));
        final requests =
            <({String method, String path, String? bearer, Object? body})>[];
        const expires = '2027-02-01T00:30:00Z';
        const starts = '2027-02-01T00:01:00Z';
        fixture.listen((request) async {
          final response = request.response;
          final raw = await utf8.decoder.bind(request).join();
          final method = request.method;
          final path = request.uri.path;
          requests.add((
            method: method,
            path: path,
            bearer: request.headers.value(HttpHeaders.authorizationHeader),
            body: raw.isEmpty ? null : jsonDecode(raw),
          ));
          response.headers.contentType = ContentType.json;
          response.write(
            jsonEncode(switch ((method, path)) {
              ('POST', '/fixture/v1/sessions') => {
                'id': 'session-1',
                'code': 'ABC124',
                'token': 'host-token',
                'role': 'host',
                'expiresAt': expires,
              },
              ('POST', '/fixture/v1/sessions/join') => {
                'id': 'session-1',
                'token': 'guest-token',
                'role': 'guest',
                'expiresAt': expires,
              },
              ('GET', '/fixture/v1/sessions/session-1') => {
                'peerCode': '',
                'joined': false,
                'closed': false,
                'startAt': null,
              },
              ('POST', '/fixture/v1/sessions/session-1/ready') => {
                'peerCode': 'peer-ice-bundle',
                'joined': true,
                'closed': false,
                'startAt': starts,
              },
              _ => <String, Object?>{},
            }),
          );
          await response.close();
        });
        final client = SignalingClient(
          'http://127.0.0.1:${fixture.port}/fixture/',
        );
        addTearDown(client.close);
        final host = await client.create();
        expect(host.isHost, isTrue);
        expect(host.code, 'ABC124');
        final awaitingPeer = await client.status(host);
        expect(awaitingPeer.joined, isFalse);
        expect(awaitingPeer.peerCode, isNull);
        expect(awaitingPeer.startAt, isNull);

        final guest = await client.join('ABC124');
        expect(guest.id, host.id);
        expect(guest.isHost, isFalse);
        await client.publish(guest, 'our-ice-bundle');
        final ready = await client.ready(guest);
        expect(ready.joined, isTrue);
        expect(ready.peerCode, 'peer-ice-bundle');
        expect(ready.startAt, DateTime.parse(starts));
        await client.end(host);

        expect(requests.map((request) => request.bearer), [
          null,
          'Bearer host-token',
          null,
          'Bearer guest-token',
          'Bearer guest-token',
          'Bearer host-token',
        ]);
        expect(requests[2].body, {'code': 'ABC124'});
        expect(requests[3].body, {'code': 'our-ice-bundle'});
        expect(requests.last.method, 'DELETE');
      },
    );

    test('does not follow a redirect or leak a session bearer', () async {
      final fixture = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => fixture.close(force: true));
      var redirected = false;
      fixture.listen((request) async {
        final response = request.response;
        if (request.uri.path == '/v1/sessions') {
          response.write(
            jsonEncode({
              'id': 'session-1',
              'token': 'secret',
              'role': 'host',
              'expiresAt': '2027-02-01T00:30:00Z',
            }),
          );
        } else if (request.uri.path == '/v1/sessions/session-1') {
          response
            ..statusCode = HttpStatus.temporaryRedirect
            ..headers.set(HttpHeaders.locationHeader, '/redirect-target');
        } else {
          redirected = true;
        }
        await response.close();
      });
      final client = SignalingClient('http://127.0.0.1:${fixture.port}');
      addTearDown(client.close);

      final session = await client.create();
      await expectLater(
        client.status(session),
        throwsA(
          isA<SignalingException>().having(
            (error) => error.statusCode,
            'statusCode',
            HttpStatus.temporaryRedirect,
          ),
        ),
      );
      expect(redirected, isFalse);
    });
  });
}

String _alterInvite(
  InboundInvite invite,
  void Function(Map<String, dynamic>) modify,
) {
  final encoded = invite.encode().substring('nat-inbound:'.length);
  final object = jsonDecode(utf8.decode(base64Url.decode(encoded)));
  modify(object as Map<String, dynamic>);
  return 'nat-inbound:${base64UrlEncode(utf8.encode(jsonEncode(object)))}';
}
