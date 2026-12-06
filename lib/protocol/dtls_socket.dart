import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:openssl_bindings/dtls.dart' as openssl;

/// A connected DTLS datagram channel using OpenSSL's PKI and DNS name checks.
class VerifiedDtlsSocket {
  VerifiedDtlsSocket._(this._socket, this._client, this._connection) {
    // Keep the package's single-subscription stream drained during shutdown,
    // including when the caller has already cancelled its receive listener.
    _subscription = _connection.listen(
      _incoming.add,
      onError: _incoming.addError,
      onDone: () => unawaited(_incoming.close()),
    );
  }

  /// Trust anchors from a platform's system store when OpenSSL cannot read it.
  static Future<List<Uint8List>> Function()? platformSystemRoots;

  static Future<VerifiedDtlsSocket> connect({
    required InternetAddress address,
    required int port,
    required String hostname,
    InternetAddress? sourceAddress,
    int sourcePort = 0,
    Duration timeout = const Duration(seconds: 4),
    List<String> trustedRootsPem = const [],
  }) async {
    final name = hostname.replaceFirst(RegExp(r'\.$'), '');
    if (InternetAddress.tryParse(name) != null ||
        name.length > 253 ||
        name.split('.').any((label) => !_dnsLabel.hasMatch(label))) {
      throw const FormatException('diagnostic.dtlsDnsIdentityRequired');
    }
    RangeError.checkValueInInterval(port, 1, 65535, 'port');
    RangeError.checkValueInInterval(sourcePort, 0, 65535, 'sourcePort');
    if (timeout <= Duration.zero) {
      throw const FormatException('diagnostic.dtlsPositiveTimeoutRequired');
    }
    final bindAddress =
        sourceAddress ??
        (address.type == InternetAddressType.IPv6
            ? InternetAddress.anyIPv6
            : InternetAddress.anyIPv4);
    if (bindAddress.type != address.type) {
      throw const FormatException('diagnostic.dtlsAddressFamiliesMismatch');
    }

    final rootCertificates = [
      ...await _trustedRoots(),
      ...trustedRootsPem.map(openssl.PemCertificate.new),
    ];
    final socket = await RawDatagramSocket.bind(
      bindAddress,
      sourcePort,
      reuseAddress: false,
    );
    openssl.DtlsClient? client;
    var connected = false;
    try {
      client = openssl.DtlsClient(
        socket,
        sslPath: _libraryPath(
          'OPENSSL_LIBSSL_PATH',
          const String.fromEnvironment('NAT_DTLS_LIB_SSL'),
          'libssl',
        ),
        cryptoPath: _libraryPath(
          'OPENSSL_LIBCRYPTO_PATH',
          const String.fromEnvironment('NAT_DTLS_LIB_CRYPTO'),
          'libcrypto',
        ),
      );
      final connection = await client.connect(
        address,
        port,
        openssl.DtlsClientContext(
          verify: true,
          withTrustedRoots: true,
          rootCertificates: rootCertificates,
          securityLevel: 2,
        ),
        hostname: name,
        timeout: timeout,
      );
      final channel = VerifiedDtlsSocket._(socket, client, connection);
      connected = true;
      return channel;
    } on openssl.OpenSslLoadException catch (error) {
      throw UnsupportedError(
        diagnosticToken('dtlsLibraryFailed', [(error.message)]),
      );
    } finally {
      if (!connected) {
        try {
          await client?.close(closeExternalSocket: true);
        } finally {
          socket.close();
        }
      }
    }
  }

  static final _dnsLabel = RegExp(
    r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$',
  );

  final RawDatagramSocket _socket;
  final openssl.DtlsClient _client;
  final openssl.DtlsConnection _connection;
  final _incoming = StreamController<Datagram>.broadcast();
  late final StreamSubscription<Datagram> _subscription;
  Future<void>? _closing;

  Stream<Datagram> get incoming => _incoming.stream;
  InternetAddress get localAddress => _socket.address;
  int get localPort => _socket.port;

  Future<void> send(List<int> data) async {
    if (_closing != null) {
      throw const SocketException('diagnostic.dtlsChannelClosed');
    }
    final bytesWritten = await _connection.send(data);
    if (bytesWritten != data.length) {
      throw const SocketException('diagnostic.dtlsPartialSend');
    }
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    try {
      await _client.close(closeExternalSocket: true);
    } finally {
      _socket.close();
      await _subscription.cancel();
      unawaited(_incoming.close());
    }
  }
}

String? _libraryPath(
  String environmentKey,
  String configured,
  String basename,
) {
  final environment = Platform.environment[environmentKey];
  if (environment != null && environment.isNotEmpty) return environment;
  if (configured.isNotEmpty) return configured;
  if (Platform.isMacOS) {
    for (final prefix in ['/opt/homebrew', '/usr/local']) {
      final path = '$prefix/opt/openssl@3/lib/$basename.3.dylib';
      if (File(path).existsSync()) return path;
    }
  }
  return null;
}

Future<List<openssl.Certificate>> _trustedRoots() async {
  const configured = String.fromEnvironment('NAT_DTLS_CA_FILE');
  final path = Platform.environment['NAT_DTLS_CA_FILE'] ?? configured;
  final platformRoots =
      await VerifiedDtlsSocket.platformSystemRoots?.call() ?? const [];
  final roots = [
    for (final certificate in platformRoots)
      openssl.DerCertificate(certificate),
  ];
  if (path.isEmpty) return roots;
  final file = File(path);
  if (await file.length() > 2 * 1024 * 1024) {
    throw const FormatException('diagnostic.dtlsCaTooLarge');
  }
  final matches = RegExp(
    r'-----BEGIN CERTIFICATE-----[\s\S]*?-----END CERTIFICATE-----',
  ).allMatches(await file.readAsString());
  final certificates = [
    for (final match in matches) openssl.PemCertificate(match.group(0)!),
  ];
  if (certificates.isEmpty) {
    throw const FormatException('diagnostic.dtlsCaHasNoCertificate');
  }
  return [...roots, ...certificates];
}
