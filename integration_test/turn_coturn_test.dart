// This opt-in test uses two allocations on a dedicated coturn fixture that
// permits its advertised relay addresses to communicate with one another.
// Set NAT_TEST_COTURN=1, NAT_TEST_TURN_USER, and NAT_TEST_TURN_PASSWORD.
// Optional NAT_TEST_TURN_HOST, NAT_TEST_TURN_PORT, and NAT_TEST_TURNS_PORT
// default to localhost, 34780, and 53490. NAT_TEST_TURN_FAMILY defaults to
// ipv4, and also accepts ipv6. Set NAT_DTLS_CA_FILE to trust a fixture CA
// with OpenSSL. The same CA file is added to Dart TLS trust in this process.
// Keep fixture-only peer rules separate from production TURN configuration.
import 'dart:io';

import 'package:nat_tester/stun.dart';
import 'package:test/test.dart';

void main() {
  final environment = Platform.environment;
  final enabled = environment['NAT_TEST_COTURN'] == '1';
  final host = environment['NAT_TEST_TURN_HOST'] ?? 'localhost';
  final port = environment['NAT_TEST_TURN_PORT'] ?? '34780';
  final securePort = environment['NAT_TEST_TURNS_PORT'] ?? '53490';
  final authority =
      InternetAddress.tryParse(host)?.type == InternetAddressType.IPv6
      ? '[$host]'
      : host;
  final user = environment['NAT_TEST_TURN_USER'] ?? '';
  final password = environment['NAT_TEST_TURN_PASSWORD'] ?? '';
  final familyName = environment['NAT_TEST_TURN_FAMILY'] ?? 'ipv4';
  final family = TurnAddressFamily.values.firstWhere(
    (value) => value.name == familyName,
    orElse: () => TurnAddressFamily.auto,
  );
  final dtlsUri = 'turns:$authority:$securePort?transport=udp';

  group(
    'Authenticated coturn interoperability',
    skip: enabled
        ? false
        : 'Set NAT_TEST_COTURN=1 to use the dedicated fixture.',
    () {
      setUpAll(() {
        if (user.isEmpty || password.isEmpty) {
          throw StateError(
            'Set NAT_TEST_TURN_USER and NAT_TEST_TURN_PASSWORD.',
          );
        }
        if (family == TurnAddressFamily.auto) {
          throw StateError('NAT_TEST_TURN_FAMILY must be ipv4 or ipv6.');
        }
        final caFile = environment['NAT_DTLS_CA_FILE'];
        if (caFile != null && caFile.isNotEmpty) {
          SecurityContext.defaultContext.setTrustedCertificates(caFile);
        }
      });

      final cases = [
        (
          'turn:$authority:$port?transport=udp',
          TurnTransport.udp,
          TurnRelayTransport.udp,
        ),
        (
          'turn:$authority:$port?transport=tcp',
          TurnTransport.tcp,
          TurnRelayTransport.udp,
        ),
        (
          'turns:$authority:$securePort?transport=tcp',
          TurnTransport.tls,
          TurnRelayTransport.udp,
        ),
        (dtlsUri, TurnTransport.dtls, TurnRelayTransport.udp),
        (
          'turn:$authority:$port?transport=tcp',
          TurnTransport.tcp,
          TurnRelayTransport.tcp,
        ),
        (
          'turns:$authority:$securePort?transport=tcp',
          TurnTransport.tls,
          TurnRelayTransport.tcp,
        ),
      ];
      for (final (uri, transport, relayTransport) in cases) {
        test(
          '${transport.name} control / ${relayTransport.name} relay',
          () async {
            final result = await probeTurn(
              uri,
              user,
              password,
              serverFamily: family,
              relayFamily: family,
              relayTransport: relayTransport,
            );
            expect(result.transport, transport);
            expect(result.relayTransport, relayTransport);
            expect(result.firstRelay, isNot(result.secondRelay));
            expect(result.initialLifetime!.inSeconds, greaterThan(0));
            expect(result.refreshedLifetime!.inSeconds, greaterThan(0));
            expect(result.releaseConfirmed, isTrue);
            if (relayTransport == TurnRelayTransport.udp) {
              expect(result.sendDataRoundTrip, isNotNull);
              expect(result.channelDataRoundTrip, isNotNull);
            } else {
              expect(result.tcpRelayRoundTrip, isNotNull);
            }
          },
          timeout: const Timeout(Duration(seconds: 60)),
        );
      }

      test('RFC 6062 rejects DTLS control for TCP relay', () {
        return expectLater(
          probeTurn(
            dtlsUri,
            user,
            password,
            serverFamily: family,
            relayTransport: TurnRelayTransport.tcp,
          ),
          throwsA(isA<UnsupportedError>()),
        );
      });
    },
  );
}
