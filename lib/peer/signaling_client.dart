import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

typedef JsonObject = Map<String, dynamic>;

class PairingSession {
  PairingSession.fromJson(JsonObject data)
    : id = data['id'] as String,
      code = data['code'] as String?,
      token = data['token'] as String,
      isHost = data['role'] == 'host',
      expiresAt = DateTime.parse(data['expiresAt'] as String);

  final String id;
  final String? code;
  final String token;
  final bool isHost;
  final DateTime expiresAt;
}

class PairingSnapshot {
  PairingSnapshot.fromJson(JsonObject data)
    : joined = data['joined'] == true,
      closed = data['closed'] == true,
      peerCode = switch (data['peerCode']) {
        final String value when value.isNotEmpty => value,
        _ => null,
      },
      startAt = switch (data['startAt']) {
        final String value => DateTime.tryParse(value),
        _ => null,
      };

  final bool joined;
  final bool closed;
  final String? peerCode;
  final DateTime? startAt;
}

typedef TurnCredentials = ({
  List<String> uris,
  String username,
  String password,
});
typedef ProbeTicket = ({String token, String host, int port});
typedef ProbeObservation = ({String status, String? address, int? port});

class SignalingException implements Exception {
  const SignalingException(this.statusCode, this.code);
  final int statusCode;
  final String code;

  @override
  String toString() => diagnosticToken('signalingHttpError', [statusCode.toString(), code]);
}

class SignalingClient {
  SignalingClient(String base) : _base = Uri.parse(base.trim()) {
    if (_base.host.isEmpty ||
        (_base.scheme != 'https' &&
            !(_base.scheme == 'http' &&
                (_base.host == 'localhost' ||
                    InternetAddress.tryParse(_base.host)?.isLoopback ==
                        true))) ||
        _base.hasQuery ||
        _base.hasFragment ||
        _base.userInfo.isNotEmpty) {
      throw const FormatException('diagnostic.signalingHttpsRequired');
    }
    _client.connectionTimeout = const Duration(seconds: 8);
  }

  final HttpClient _client = HttpClient();
  final Uri _base;
  static const _timeout = Duration(seconds: 10);

  Future<PairingSession> create() async =>
      PairingSession.fromJson(await _request('POST', ['v1', 'sessions']));

  Future<PairingSession> join(String code) async => PairingSession.fromJson(
    await _request('POST', ['v1', 'sessions', 'join'], body: {'code': code}),
  );

  Future<PairingSnapshot> status(PairingSession session) async =>
      PairingSnapshot.fromJson(await _sessionRequest('GET', session));

  Future<void> publish(PairingSession session, String code) async {
    await _sessionRequest('PUT', session, ['candidate'], {'code': code});
  }

  Future<PairingSnapshot> ready(PairingSession session) async =>
      PairingSnapshot.fromJson(
        await _sessionRequest('POST', session, ['ready']),
      );

  Future<TurnCredentials> turn(PairingSession session) async {
    final data = await _sessionRequest('GET', session, ['turn']);
    return (
      uris: List<String>.unmodifiable(data['uris'] as List),
      username: data['username'] as String,
      password: data['password'] as String,
    );
  }

  Future<ProbeTicket> probeTicket(
    PairingSession session,
    int delayMs, {
    required String transport,
  }) async {
    final data = await _sessionRequest(
      'POST',
      session,
      ['probe-ticket'],
      {'delayMs': delayMs, 'transport': transport},
    );
    return (
      token: data['token'] as String,
      host: data['host'] as String,
      port: data['port'] as int,
    );
  }

  Future<ProbeObservation> probeStatus(
    PairingSession session,
    String ticket,
  ) async {
    final data = await _sessionRequest('GET', session, [
      'probe-ticket',
      ticket,
    ]);
    return (
      status: data['status'] as String,
      address: data['observedAddress'] as String?,
      port: data['observedPort'] as int?,
    );
  }

  Future<void> end(PairingSession session) async {
    await _sessionRequest('DELETE', session);
  }

  Future<JsonObject> _sessionRequest(
    String method,
    PairingSession session, [
    List<String> tail = const [],
    JsonObject? body,
  ]) => _request(
    method,
    ['v1', 'sessions', session.id, ...tail],
    token: session.token,
    body: body,
  );

  Future<JsonObject> _request(
    String method,
    List<String> path, {
    String? token,
    JsonObject? body,
  }) async {
    final target = _base.replace(
      pathSegments: [
        ..._base.pathSegments.where((part) => part.isNotEmpty),
        ...path,
      ],
    );
    final request = await _client.openUrl(method, target).timeout(_timeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close().timeout(_timeout);
    final bytes = await (() async {
      final data = <int>[];
      await for (final chunk in response) {
        if (data.length + chunk.length > 128 * 1024) {
          throw const FormatException('diagnostic.signalingResponseTooLarge');
        }
        data.addAll(chunk);
      }
      return data;
    })().timeout(_timeout);
    JsonObject data = {};
    if (bytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded case final JsonObject value) data = value;
      } on FormatException {
        if (response.statusCode >= 200 && response.statusCode < 300) rethrow;
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SignalingException(
        response.statusCode,
        data['error'] as String? ?? 'unexpected_response',
      );
    }
    return data;
  }

  void close() => _client.close(force: true);
}
