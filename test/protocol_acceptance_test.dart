import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:nat_tester/protocol/dtls_socket.dart';
import 'package:nat_tester/protocol/stun_capture.dart';
import 'package:nat_tester/protocol/stun_message.dart';
import 'package:nat_tester/protocol/stun_transport.dart';
import 'package:openssl_bindings/dtls.dart' show OpenSslDtlsHandshakeException;
import 'package:test/test.dart';

const _client = StunBindingClient();
final _ipv4 = InternetAddress.loopbackIPv4;

void main() {
  group('STUN Binding transports on loopback', () {
    test(
      'UDP rejects an unrelated transaction and captures exact packets',
      () async {
        final observations = <StunPacketObservation>[];
        final server = await RawDatagramSocket.bind(_ipv4, 0);
        addTearDown(server.close);
        final subscription = server.listen((event) {
          if (event != RawSocketEvent.read) return;
          final request = server.receive();
          if (request == null) return;
          final matching = _response(request.data, request.port);
          final unrelated = Uint8List.fromList(matching)..[9] ^= 0x80;
          server
            ..send(unrelated, request.address, request.port)
            ..send(matching, request.address, request.port);
        });
        addTearDown(subscription.cancel);
        final result = await _client.query(
          StunTarget(_ipv4.address, server.port, StunTransport.udp),
          sourceAddress: _ipv4,
          retries: 0,
          observe: observations.add,
        );
        expect(result.transmissions, 1);
        expect(result.response.mapped, result.local);
        expect(result.source, (address: _ipv4, port: server.port));
        expect(observations.map((packet) => packet.outbound), [
          true,
          false,
          false,
        ]);
        expect(observations.first.source, result.local);
        expect(observations.last.source, result.source);

        final pcap = encodeStunCapture(observations);
        final bytes = ByteData.sublistView(pcap);
        expect(bytes.getUint32(0, Endian.little), 0xa1b2c3d4);
        expect(bytes.getUint32(20, Endian.little), 252);
        var record = 24;
        for (final observation in observations) {
          final captureSize = bytes.getUint32(record + 8, Endian.little);
          expect(bytes.getUint32(record + 12, Endian.little), captureSize);
          var option = record + 16;
          final end = option + captureSize;
          final fields = <int, Uint8List>{};
          while (true) {
            final type = bytes.getUint16(option);
            final length = bytes.getUint16(option + 2);
            option += 4;
            if (type == 0) break;
            fields[type] = Uint8List.sublistView(pcap, option, option + length);
            option += (length + 3) & ~3;
          }
          expect(ascii.decode(fields[12]!), 'stun');
          expect(fields[20], observation.source.address.rawAddress);
          expect(fields[21], observation.destination.address.rawAddress);
          expect(
            ByteData.sublistView(fields[25]!).getUint32(0),
            observation.source.port,
          );
          expect(
            ByteData.sublistView(fields[26]!).getUint32(0),
            observation.destination.port,
          );
          expect(pcap.sublist(option, end), observation.bytes);
          record = end;
        }
        expect(record, pcap.length);
      },
    );

    test('TCP decodes split and concatenated message frames', () async {
      final server = await ServerSocket.bind(_ipv4, 0);
      addTearDown(server.close);
      final subscription = server.listen(
        (socket) => unawaited(_serveStream(socket, split: true)),
      );
      addTearDown(subscription.cancel);
      final packets = <StunPacketObservation>[];
      final response = await _client.query(
        StunTarget(_ipv4.address, server.port, StunTransport.tcp),
        sourceAddress: _ipv4,
        observe: packets.add,
      );
      expect(response.response.mapped, response.local);
      expect(packets.map((packet) => packet.outbound), [true, false, false]);
      expect(packets.last.transport, 'TCP');
      expect(
        StunMessage.decode(packets.last.bytes).answers(response.request),
        isTrue,
      );
    });

    test(
      'TLS accepts trusted localhost and rejects a mismatched identity',
      () async {
        final certificate = Platform.isMacOS
            ? await _shortLivedMacCertificate()
            : _localCertificate;
        final security = SecurityContext()
          ..useCertificateChainBytes(utf8.encode(certificate))
          ..usePrivateKeyBytes(utf8.encode(_localKey));
        final listener = await SecureServerSocket.bind(_ipv4, 0, security);
        addTearDown(listener.close);
        final subscription = listener.listen(
          (socket) => unawaited(_serveStream(socket)),
          onError: (Object _) {},
        );
        addTearDown(subscription.cancel);
        final target = StunTarget(
          'localhost',
          listener.port,
          StunTransport.tls,
        );
        await expectLater(
          _client.query(target, sourceAddress: _ipv4),
          throwsA(isA<HandshakeException>()),
        );
        final context = SecurityContext()
          ..setTrustedCertificatesBytes(utf8.encode(_testCa));
        final trusted = StunBindingClient(tlsContext: context);
        final response = await trusted.query(target, sourceAddress: _ipv4);
        expect(response.response.mapped, response.local);
        expect(response.certificate, contains('localhost'));
        await expectLater(
          trusted.query(
            StunTarget(_ipv4.address, listener.port, StunTransport.tls),
            sourceAddress: _ipv4,
          ),
          throwsA(isA<HandshakeException>()),
        );
      },
    );
  });

  group('STUN short-term authentication on loopback', () {
    test('matches RFC 5769 IPv6 XOR mapping, integrity and fingerprint', () {
      // RFC 5769 §2.3. Padding intentionally contains spaces.
      final bytes = decodeHex('''
        010100482112a442b7e7a701bc34d686fa87dfae
        8022000b7465737420766563746f7220
        002000140002a1470113a9faa5d3f179bc25f4b5bed2b9d9
        00080014a382954e4be67bf11784c97c8292c275bfe3ed41
        80280004c8fb0b4c
      ''');
      final response = StunMessage.decode(bytes);
      expect(response.bindingSuccess, isTrue);
      expect(response.mapped, (
        address: InternetAddress('2001:db8:1234:5678:11:2233:4455:6677'),
        port: 32853,
      ));
      response.verifyIntegrity(
        StunShortTermCredentials(
          'evtj:h6vY',
          'VOkJxbRl1RmTxUk/WvJxBt',
          StunIntegrity.sha1,
        ),
      );
    });
    for (final algorithm in StunIntegrity.values) {
      test('${algorithm.name} authenticates and rejects tampering', () async {
        const username = 'loopback:peer';
        const password = 'local test secret';
        final credentials = StunShortTermCredentials(
          username,
          password,
          algorithm,
        );
        final server = await RawDatagramSocket.bind(_ipv4, 0);
        addTearDown(server.close);
        final requests = <StunMessage>[];
        final subscription = server.listen((event) {
          if (event != RawSocketEvent.read) return;
          final request = server.receive();
          if (request == null) return;
          requests.add(StunMessage.decode(request.data));
          final reply = _response(
            request.data,
            request.port,
            algorithm: algorithm,
            password: requests.length == 1 ? password : 'different key',
          );
          server.send(reply, request.address, request.port);
        });
        addTearDown(subscription.cancel);
        final target = StunTarget(
          _ipv4.address,
          server.port,
          StunTransport.udp,
        );
        final packets = <StunPacketObservation>[];
        final response = await _client.query(
          target,
          sourceAddress: _ipv4,
          retries: 0,
          credentials: credentials,
          observe: packets.add,
        );
        expect(response.integrity, algorithm);
        expect(
          requests.single.attribute(0x0006)?.bytes,
          ascii.encode(username),
        );
        expect(
          requests.single.attribute(algorithm.attribute)?.bytes,
          hasLength(algorithm.size),
        );
        expect(packets, isEmpty);
        await expectLater(
          _client.query(
            target,
            sourceAddress: _ipv4,
            retries: 0,
            credentials: credentials,
          ),
          throwsA(isA<StunIntegrityException>()),
        );
      });
    }

    test(
      'authenticated success also requires the exact integrity attribute',
      () {
        const password = 'local test secret';
        final credentials = StunShortTermCredentials(
          'user',
          password,
          StunIntegrity.sha256,
        );
        final request = bindingRequest(credentials: credentials);
        expect(
          () => StunMessage.decode(
            _response(request, 31415),
          ).verifyIntegrity(credentials),
          throwsA(isA<StunIntegrityException>()),
        );
        expect(
          () => StunMessage.decode(
            _response(
              request,
              31415,
              algorithm: StunIntegrity.sha1,
              password: password,
            ),
          ).verifyIntegrity(credentials),
          throwsA(isA<StunIntegrityException>()),
        );
      },
    );
  });

  final openssl = Platform.environment['NAT_TEST_OPENSSL'];
  test(
    'DTLS sends STUN after chain and hostname verification',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nat-dtls-acceptance-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final leaf = await File.fromUri(
        directory.uri.resolve('localhost.pem'),
      ).writeAsString(_localCertificate);
      final key = await File.fromUri(
        directory.uri.resolve('localhost.key'),
      ).writeAsString(_localKey);
      Future<void> withServer(Future<void> Function(int) operation) async {
        final reserve = await RawDatagramSocket.bind(_ipv4, 0);
        final port = reserve.port;
        reserve.close();
        final process = await Process.start(openssl!, [
          's_server',
          '-dtls1_2',
          '-accept',
          '${_ipv4.address}:$port',
          '-cert',
          leaf.path,
          '-key',
          key.path,
          '-quiet',
          '-naccept',
          '1',
        ]);
        final stderr = utf8.decoder.bind(process.stderr).join();
        final output = process.stdout.listen((bytes) {
          if (bytes.length < stunHeaderSize) return;
          process.stdin.add(_response(Uint8List.fromList(bytes), 32123));
        });
        try {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await operation(port);
        } finally {
          process.kill();
          await process.exitCode.timeout(const Duration(seconds: 2));
          await output.cancel();
          await stderr;
        }
      }

      await withServer((port) async {
        final trusted = StunBindingClient(dtlsTrustedRootsPem: [_testCa]);
        final result = await trusted.query(
          StunTarget('localhost', port, StunTransport.dtls),
          sourceAddress: _ipv4,
          timeout: const Duration(seconds: 3),
        );
        expect(result.response.mapped?.port, 32123);
        expect(result.certificate, contains('localhost'));
      });
      await withServer((port) async {
        await expectLater(
          VerifiedDtlsSocket.connect(
            address: _ipv4,
            port: port,
            hostname: 'incorrect.example',
            timeout: const Duration(seconds: 3),
            trustedRootsPem: [_testCa],
          ),
          throwsA(isA<OpenSslDtlsHandshakeException>()),
        );
      });
      await withServer((port) async {
        await expectLater(
          VerifiedDtlsSocket.connect(
            address: _ipv4,
            port: port,
            hostname: 'localhost',
            timeout: const Duration(seconds: 3),
          ),
          throwsA(isA<OpenSslDtlsHandshakeException>()),
        );
      });
    },
    skip: openssl == null
        ? 'Set NAT_TEST_OPENSSL to run the local DTLS peer check.'
        : false,
  );
}

Future<String> _shortLivedMacCertificate() async {
  // macOS TLS policy rejects the otherwise valid long-lived test leaf.
  final directory = await Directory.systemTemp.createTemp('nat-tls-fixture-');
  try {
    final root = await File.fromUri(
      directory.uri.resolve('root.pem'),
    ).writeAsString(_testCa);
    final rootKey = await File.fromUri(
      directory.uri.resolve('root.key'),
    ).writeAsString(_testCaKey);
    final key = await File.fromUri(
      directory.uri.resolve('localhost.key'),
    ).writeAsString(_localKey);
    final request = File.fromUri(directory.uri.resolve('localhost.csr'));
    final leaf = File.fromUri(directory.uri.resolve('localhost.pem'));
    final ext = await File.fromUri(directory.uri.resolve('leaf.ext'))
        .writeAsString(
          'basicConstraints=critical,CA:FALSE\n'
          'keyUsage=critical,digitalSignature\n'
          'extendedKeyUsage=serverAuth\n'
          'subjectAltName=DNS:localhost\n'
          'authorityKeyIdentifier=keyid,issuer\n'
          'subjectKeyIdentifier=hash\n',
        );
    Future<void> openssl(List<String> args) async {
      final result = await Process.run('/usr/bin/openssl', args);
      expect(result.exitCode, 0, reason: '${result.stderr}');
    }

    await openssl([
      'req',
      '-new',
      '-key',
      key.path,
      '-subj',
      '/CN=localhost',
      '-out',
      request.path,
    ]);
    await openssl([
      'x509',
      '-req',
      '-in',
      request.path,
      '-CA',
      root.path,
      '-CAkey',
      rootKey.path,
      '-set_serial',
      '1234',
      '-days',
      '30',
      '-sha256',
      '-extfile',
      ext.path,
      '-out',
      leaf.path,
    ]);
    return await leaf.readAsString();
  } finally {
    await directory.delete(recursive: true);
  }
}

Future<void> _serveStream(Socket socket, {bool split = false}) async {
  final bytes = <int>[];
  try {
    await for (final chunk in socket) {
      bytes.addAll(chunk);
      if (bytes.length < stunHeaderSize) continue;
      final size = stunFrameSize(Uint8List.fromList(bytes));
      if (bytes.length < size) continue;
      final response = _response(
        Uint8List.fromList(bytes.take(size).toList()),
        socket.remotePort,
      );
      if (split) {
        final unrelated = Uint8List.fromList(response)..[8] ^= 0x80;
        socket.add([...unrelated, ...response.take(7)]);
        await socket.flush();
        await Future<void>.delayed(const Duration(milliseconds: 15));
        socket.add(response.sublist(7));
      } else {
        socket.add(response);
      }
      await socket.flush();
      return;
    }
  } finally {
    await socket.close();
  }
}

Uint8List _response(
  Uint8List request,
  int port, {
  StunIntegrity? algorithm,
  String password = '',
}) {
  final base = Uint8List(32);
  base.setRange(4, 20, request.sublist(4, 20));
  final data = ByteData.sublistView(base)
    ..setUint16(0, 0x0101)
    ..setUint16(2, 12)
    ..setUint16(20, 0x0020)
    ..setUint16(22, 8)
    ..setUint8(25, 1)
    ..setUint16(26, port ^ 0x2112);
  final ip = _ipv4.rawAddress;
  for (var i = 0; i < ip.length; i++) {
    base[28 + i] = ip[i] ^ base[4 + i];
  }
  if (algorithm == null) return base;
  data.setUint16(2, 16 + algorithm.size);
  final hash = Hmac(
    algorithm == StunIntegrity.sha1 ? sha1 : sha256,
    ascii.encode(password),
  );
  final value = hash.convert(base).bytes;
  final header = ByteData(4)
    ..setUint16(0, algorithm.attribute)
    ..setUint16(2, value.length);
  return Uint8List.fromList([
    ...base,
    ...header.buffer.asUint8List(),
    ...value,
  ]);
}

// Test-only loopback identities valid from 2020 to 2046.
const _testCa = '''
-----BEGIN CERTIFICATE-----
MIIBgTCCASegAwIBAgIBATAKBggqhkjOPQQDAjAoMSYwJAYDVQQDDB1QdXJlTkFU
Q2hlY2sgbG9vcGJhY2sgdGVzdCBDQTAeFw0yMDAxMDEwMDAwMDBaFw00NjAxMDEw
MDAwMDBaMCgxJjAkBgNVBAMMHVB1cmVOQVRDaGVjayBsb29wYmFjayB0ZXN0IENB
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEKCBjtr1+MqXgXsSAgusvKQG62hkK
Bj6258ivLGDOESr/RU2LRXaI4lObgNpH3+K8HznEP1j9pR/6jNhmufXe9aNCMEAw
DwYDVR0TAQH/BAUwAwEB/zAOBgNVHQ8BAf8EBAMCAQYwHQYDVR0OBBYEFPD8D+k4
Dx96TiYE4UyXQpIQFUUxMAoGCCqGSM49BAMCA0gAMEUCIQDPm56sntndQz0xJEoS
11KCKmAAs71hQTWvnPOhNOQZXQIgRylpXoTIg4yEkdXBcrhjB9cVWrsWIjYwXIB9
th0mQBg=
-----END CERTIFICATE-----
''';

const _localCertificate = '''
-----BEGIN CERTIFICATE-----
MIIBdTCCARygAwIBAgIBAjAKBggqhkjOPQQDAjAoMSYwJAYDVQQDDB1QdXJlTkFU
Q2hlY2sgbG9vcGJhY2sgdGVzdCBDQTAeFw0yMDAxMDEwMDAwMDBaFw00NjAxMDEw
MDAwMDBaMBQxEjAQBgNVBAMMCWxvY2FsaG9zdDBZMBMGByqGSM49AgEGCCqGSM49
AwEHA0IABHTiOmgyBqsYIxqL/YvzcazScac0KtBm6RBuY+my+VYfiocut28Jzo5d
XVeMvWi7KZo1CKXfcFn0PXXpmwTQ6bCjSzBJMAwGA1UdEwEB/wQCMAAwDgYDVR0P
AQH/BAQDAgeAMBMGA1UdJQQMMAoGCCsGAQUFBwMBMBQGA1UdEQQNMAuCCWxvY2Fs
aG9zdDAKBggqhkjOPQQDAgNHADBEAiBF6hUQvnJOrlVfptClr5MtB1pU3nXOtzZ3
E+SwRecRuQIgCKf7YHyPEm+LcvecKtD45pSed8DLDGn6BznRGaK6j9o=
-----END CERTIFICATE-----
''';

const _localKey = '''
-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgRUvxq8xzSlLW0DN7
LJmKtUs9cFihg1YGlfLQXtocNTKhRANCAAR04jpoMgarGCMai/2L83Gs0nGnNCrQ
ZukQbmPpsvlWH4qHLrdvCc6OXV1XjL1ouymaNQil33BZ9D116ZsE0Omw
-----END PRIVATE KEY-----
''';

const _testCaKey = '''
-----BEGIN PRIVATE KEY-----
MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgBc6jl2acXOQ6D+x5
HrjyQCeM3f7UPCjSWDeiYfiywsChRANCAAQoIGO2vX4ypeBexICC6y8pAbraGQoG
PrbnyK8sYM4RKv9FTYtFdojiU5uA2kff4rwfOcQ/WP2lH/qM2Ga59d71
-----END PRIVATE KEY-----
''';
