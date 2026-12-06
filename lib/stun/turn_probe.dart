import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart' as crypto;
import '../protocol/dtls_socket.dart';
import '../protocol/stun_message.dart';
import '../protocol/stun_stream.dart';
import 'stun_packet.dart';
import '../protocol/stun_datagram.dart';
import 'binding_exchange.dart';

const _turnAllocate = 0x0003;
const _turnRefresh = 0x0004;
const _turnPermission = 0x0008;
const _turnChannelBind = 0x0009;
const _turnConnect = 0x000a;
const _turnConnectionBind = 0x000b;
const _turnConnectionAttempt = 0x001c;
const _turnConnectionId = 0x002a;
const _turnSend = 0x0016;
const _turnData = 0x0017;
const _turnLifetime = 0x000d;
const _turnPeerAddress = 0x0012;
const _turnPayload = 0x0013;
const _turnChannelNumber = 0x4000;

enum TurnTransport { udp, tcp, tls, dtls }

enum TurnRelayTransport { udp, tcp }

enum TurnAddressFamily { auto, ipv4, ipv6 }

class TurnProbeCancelled implements Exception {
  const TurnProbeCancelled();

  @override
  String toString() => 'diagnostic.turnProbeCancelled';
}

class TurnProbeResult {
  const TurnProbeResult(
    this.server,
    this.firstRelay,
    this.secondRelay,
    this.roundTrip, {
    this.transport = TurnTransport.udp,
    this.relayTransport = TurnRelayTransport.udp,
    this.tcpRelayRoundTrip,
    this.sendDataRoundTrip,
    this.channelDataRoundTrip,
    this.initialLifetime,
    this.refreshedLifetime,
    this.releaseConfirmed,
  });

  final String server;
  final String firstRelay;
  final String secondRelay;
  final Duration roundTrip;
  final TurnTransport transport;
  final TurnRelayTransport relayTransport;
  final Duration? tcpRelayRoundTrip;
  final Duration? sendDataRoundTrip;
  final Duration? channelDataRoundTrip;
  final Duration? initialLifetime;
  final Duration? refreshedLifetime;
  final bool? releaseConfirmed;
}

/// Runs two authenticated allocations on independent connections. Both
/// allocations use an experimental payload that must cross the relay twice.
Future<TurnProbeResult> probeTurn(
  String server,
  String username,
  String password, {
  TurnTransport? transport,
  TurnRelayTransport relayTransport = TurnRelayTransport.udp,
  TurnAddressFamily serverFamily = TurnAddressFamily.auto,
  TurnAddressFamily relayFamily = TurnAddressFamily.auto,
  void Function(String)? onLog,
  bool Function()? shouldCancel,
}) async {
  if (username.trim().isEmpty ||
      password.isEmpty ||
      utf8.encode(username).length > 512 ||
      password.length > 4096) {
    throw const FormatException('diagnostic.invalidTurnCredentials');
  }
  void checkCancellation() {
    if (shouldCancel?.call() == true) {
      throw const TurnProbeCancelled();
    }
  }

  checkCancellation();
  final target = await _resolveTurnTarget(
    server,
    transport,
    serverFamily,
    fallback: relayTransport == TurnRelayTransport.tcp
        ? TurnTransport.tcp
        : TurnTransport.udp,
  );
  if (relayTransport == TurnRelayTransport.tcp &&
      target.transport != TurnTransport.tcp &&
      target.transport != TurnTransport.tls) {
    throw UnsupportedError('diagnostic.tcpRelayNeedsTcpOrTls');
  }
  onLog?.call(
    diagnosticToken('turnConnectTarget', [
      target.transport.name.toUpperCase(),
      endpointText(target.endpoint),
    ]),
  );
  checkCancellation();
  final first = await _TurnAllocation.open(
    target,
    username,
    password,
    relayFamily,
    relayTransport,
  );
  _TurnAllocation? second;
  Duration? sendDataElapsed;
  Duration? channelElapsed;
  Duration? tcpRelayElapsed;
  late Duration? refreshedLifetime;
  bool? secondReleased;
  bool? firstReleased;
  try {
    onLog?.call(
      diagnosticToken('turnRelayAllocated', ['A', endpointText(first.relay!)]),
    );
    checkCancellation();
    second = await _TurnAllocation.open(
      target,
      username,
      password,
      relayFamily,
      relayTransport,
    );
    onLog?.call(
      diagnosticToken('turnRelayAllocated', ['B', endpointText(second.relay!)]),
    );
    final firstRelay = first.relay!;
    final secondRelay = second.relay!;
    if (firstRelay == secondRelay ||
        firstRelay.address.type != secondRelay.address.type) {
      throw const FormatException('diagnostic.invalidTurnRelayPair');
    }

    checkCancellation();
    refreshedLifetime = await first.refresh(240);
    onLog?.call(
      diagnosticToken('turnRefreshSucceeded', [
        refreshedLifetime?.inSeconds.toString() ?? '?',
      ]),
    );
    checkCancellation();
    await first.allow(secondRelay);
    await second.allow(firstRelay);
    onLog?.call('diagnostic.turnCreatePermissionSucceeded');
    checkCancellation();
    if (relayTransport == TurnRelayTransport.tcp) {
      tcpRelayElapsed = await _measureTcpRelay(
        first,
        second,
        target,
        log: onLog,
        checkCancellation: checkCancellation,
      );
      onLog?.call('diagnostic.turnTcpVerified');
    } else {
      sendDataElapsed = await _measureRelay(first, second, channelData: false);
      onLog?.call('diagnostic.turnSendDataVerified');

      checkCancellation();
      await first.bind(secondRelay);
      await second.bind(firstRelay);
      onLog?.call('diagnostic.turnChannelBound');
      checkCancellation();
      channelElapsed = await _measureRelay(first, second, channelData: true);
      onLog?.call('diagnostic.turnChannelDataVerified');
    }
  } finally {
    try {
      if (second != null) secondReleased = await second.close();
    } finally {
      firstReleased = await first.close();
    }
    if (secondReleased != null) {
      onLog?.call(
        secondReleased
            ? diagnosticToken('turnRelayReleased', ['B'])
            : diagnosticToken('turnRelayReleaseUnconfirmed', ['B']),
      );
    }
    onLog?.call(
      firstReleased
          ? diagnosticToken('turnRelayReleased', ['A'])
          : diagnosticToken('turnRelayReleaseUnconfirmed', ['A']),
    );
  }
  checkCancellation();
  return TurnProbeResult(
    endpointText(target.endpoint),
    endpointText(first.relay!),
    endpointText(second.relay!),
    tcpRelayElapsed ?? sendDataElapsed!,
    transport: target.transport,
    relayTransport: relayTransport,
    tcpRelayRoundTrip: tcpRelayElapsed,
    sendDataRoundTrip: sendDataElapsed,
    channelDataRoundTrip: channelElapsed,
    initialLifetime: first.initialLifetime,
    refreshedLifetime: refreshedLifetime,
    releaseConfirmed: firstReleased == true && secondReleased == true,
  );
}

Future<Duration> _measureTcpRelay(
  _TurnAllocation first,
  _TurnAllocation second,
  _TurnTarget target, {
  required void Function(String)? log,
  required void Function() checkCancellation,
}) async {
  final incoming = Completer<Uint8List>();
  second.channel.receive = (bytes) {
    final message = _decodeTurnReply(bytes, second.server);
    if (message?.type != _turnConnectionAttempt ||
        message?.address(_turnPeerAddress) != first.relay) {
      return;
    }
    final id = message?.attribute(_turnConnectionId);
    if (id?.length == 4 && !incoming.isCompleted) incoming.complete(id!);
  };
  _TurnChannel? firstData;
  _TurnChannel? secondData;
  try {
    final reply = await first.request(
      _turnConnect,
      (transaction) => {
        _turnPeerAddress: encodeStunXorAddress(second.relay!, transaction),
      },
    );
    final firstId = reply.attribute(_turnConnectionId);
    if (firstId == null || firstId.length != 4) {
      throw const FormatException('diagnostic.turnConnectionIdMissing');
    }
    final secondId = await incoming.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () =>
          throw const SocketException('diagnostic.turnConnectNotObserved'),
    );
    log?.call('diagnostic.turnConnectConfirmed');
    checkCancellation();
    firstData = await first.openTcpData(target, firstId);
    secondData = await second.openTcpData(target, secondId);
    log?.call('diagnostic.turnConnectionBound');
    checkCancellation();
    final outbound = Uint8List.fromList(utf8.encode(newProbeToken()));
    final inbound = Uint8List.fromList(utf8.encode(newProbeToken()));
    final clock = Stopwatch()..start();
    await _verifyTcpData(firstData, secondData, outbound);
    await _verifyTcpData(secondData, firstData, inbound);
    return clock.elapsed;
  } finally {
    second.channel.receive = null;
    try {
      await secondData?.close();
    } finally {
      await firstData?.close();
    }
  }
}

Future<void> _verifyTcpData(
  _TurnChannel sender,
  _TurnChannel receiver,
  Uint8List payload,
) async {
  var received = 0;
  final result = Completer<void>();
  receiver.receive = (bytes) {
    if (result.isCompleted) return;
    for (final byte in bytes) {
      if (received >= payload.length || byte != payload[received]) {
        result.completeError(
          const FormatException('diagnostic.turnTcpDataMismatch'),
        );
        return;
      }
      received++;
    }
    if (received == payload.length) result.complete();
  };
  receiver.fail = (error, stack) {
    if (!result.isCompleted) result.completeError(error, stack);
  };
  try {
    sender.send(payload);
    await result.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () =>
          throw const SocketException('diagnostic.turnTcpDataTimeout'),
    );
  } finally {
    receiver.receive = null;
    receiver.fail = null;
  }
}

Future<Duration> _measureRelay(
  _TurnAllocation first,
  _TurnAllocation second, {
  required bool channelData,
}) async {
  final payload = Uint8List.fromList(utf8.encode('${newProbeToken()}!'));
  final clock = Stopwatch()..start();
  await _relayData(first, second, payload, channelData: channelData);
  await _relayData(second, first, payload, channelData: channelData);
  return clock.elapsed;
}

Future<void> _relayData(
  _TurnAllocation sender,
  _TurnAllocation receiver,
  Uint8List payload, {
  required bool channelData,
}) async {
  final result = Completer<bool>();
  final peer = receiver.relay!;
  receiver.channel.receive = (packet) {
    if (result.isCompleted) return;
    final data = switch (channelData) {
      true => _decodeChannelData(packet, _turnChannelNumber),
      false => _decodeTurnData(packet, receiver.server, sender.relay!),
    };
    if (data == null || data.length != payload.length) return;
    for (var i = 0; i < data.length; i++) {
      if (data[i] != payload[i]) return;
    }
    result.complete(true);
  };
  void reportFailure(Object error, StackTrace stack) {
    if (!result.isCompleted) result.completeError(error, stack);
  }

  sender.channel.fail = reportFailure;
  receiver.channel.fail = reportFailure;
  try {
    for (var i = 0; i < 3; i++) {
      final packet = channelData
          ? _encodeChannelData(payload, pad: sender.channel.isStream)
          : sender.sendIndication(peer, payload);
      sender.channel.send(packet);
      final arrived = await result.future.timeout(
        const Duration(milliseconds: 1200),
        onTimeout: () => false,
      );
      if (arrived) return;
    }
    final label = channelData ? 'ChannelData' : 'Send/Data';
    throw SocketException(diagnosticToken('turnDataMissing', [label]));
  } finally {
    sender.channel.fail = null;
    receiver.channel.receive = null;
    receiver.channel.fail = null;
  }
}

Uint8List? _decodeTurnData(
  Uint8List bytes,
  StunEndpoint server,
  StunEndpoint peer,
) {
  final reply = _decodeTurnReply(bytes, server);
  if (reply?.type != _turnData || reply?.address(_turnPeerAddress) != peer) {
    return null;
  }
  return reply?.attribute(_turnPayload);
}

Uint8List _encodeChannelData(Uint8List payload, {required bool pad}) {
  final size = 4 + payload.length;
  final bytes = Uint8List(pad ? stunAlignedSize(size) : size);
  ByteData.sublistView(bytes)
    ..setUint16(0, _turnChannelNumber)
    ..setUint16(2, payload.length);
  bytes.setRange(4, size, payload);
  return bytes;
}

Uint8List? _decodeChannelData(Uint8List bytes, int channel) {
  if (bytes.length < 4) return null;
  final view = ByteData.sublistView(bytes);
  final size = 4 + view.getUint16(2);
  if (view.getUint16(0) != channel ||
      (bytes.length != size && bytes.length != stunAlignedSize(size))) {
    return null;
  }
  return Uint8List.sublistView(bytes, 4, size);
}

Uint8List _transactionId() =>
    Uint8List.fromList(List.generate(12, (_) => stunRandom.nextInt(256)));

typedef _TurnTarget = ({
  StunEndpoint endpoint,
  String host,
  TurnTransport transport,
});

Future<_TurnTarget> _resolveTurnTarget(
  String input,
  TurnTransport? selection,
  TurnAddressFamily family, {
  required TurnTransport fallback,
}) async {
  final value = input.trim();
  final prefix = RegExp(
    r'^turn(s)?:(?://)?',
    caseSensitive: false,
  ).firstMatch(value);
  final secure = prefix?.group(1) != null;
  final authority = value.substring(prefix?.end ?? 0);
  final uri = Uri.parse('tcp://$authority');
  if (uri.host.isEmpty ||
      uri.path.isNotEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      authority.split('?').first.endsWith(':') ||
      (uri.hasQuery && !RegExp(r'^transport=(udp|tcp)$').hasMatch(uri.query))) {
    throw const FormatException('diagnostic.invalidTurnAddress');
  }
  final queryTransport = uri.queryParameters['transport'];
  final specified = switch ((secure, queryTransport)) {
    (true, 'udp') => TurnTransport.dtls,
    (true, _) => TurnTransport.tls,
    (false, 'udp') => TurnTransport.udp,
    (false, 'tcp') => TurnTransport.tcp,
    _ => null,
  };
  if (selection != null && specified != null && selection != specified) {
    throw const FormatException('diagnostic.turnTransportMismatch');
  }
  final transport = selection ?? specified ?? fallback;
  final secureTransport =
      transport == TurnTransport.tls || transport == TurnTransport.dtls;
  final port = uri.hasPort ? uri.port : (secureTransport ? 5349 : 3478);
  RangeError.checkValueInInterval(port, 1, 65535, 'port');
  final type = switch (family) {
    TurnAddressFamily.auto => InternetAddressType.any,
    TurnAddressFamily.ipv4 => InternetAddressType.IPv4,
    TurnAddressFamily.ipv6 => InternetAddressType.IPv6,
  };
  final addresses = await InternetAddress.lookup(
    uri.host,
    type: type,
  ).timeout(const Duration(seconds: 5));
  if (addresses.isEmpty) {
    throw const SocketException('diagnostic.noTurnAddress');
  }
  return (
    endpoint: (address: addresses.first, port: port),
    host: uri.host,
    transport: transport,
  );
}

StunDatagramReply? _decodeTurnReply(Uint8List bytes, StunEndpoint server) =>
    StunDatagramReply.decode(Datagram(bytes, server.address, server.port));

class _TurnChannel {
  _TurnChannel._(this.target, {this.udp, this.dtls, this.stream});

  static Future<_TurnChannel> open(_TurnTarget target) async {
    final endpoint = target.endpoint;
    if (target.transport == TurnTransport.udp) {
      final udp = StunUdpChannel(
        await RawDatagramSocket.bind(wildcardAddress(endpoint.address.type), 0),
      );
      final channel = _TurnChannel._(target, udp: udp);
      udp.receive = (packet) {
        if ((address: packet.address, port: packet.port) == endpoint) {
          channel.receive?.call(packet.data);
        }
      };
      udp.fail = channel._fail;
      return channel;
    }

    const timeout = Duration(seconds: 5);
    if (target.transport == TurnTransport.dtls) {
      final dtls = await VerifiedDtlsSocket.connect(
        address: endpoint.address,
        port: endpoint.port,
        hostname: target.host,
        timeout: timeout,
      );
      final channel = _TurnChannel._(target, dtls: dtls);
      channel._dtlsSubscription = dtls.incoming.listen(
        (packet) {
          if ((address: packet.address, port: packet.port) == endpoint) {
            channel.receive?.call(packet.data);
          }
        },
        onError: channel._fail,
        onDone: channel._onDone,
      );
      return channel;
    }
    final stream = await connectStunStream(
      endpoint.address,
      endpoint.port,
      timeout: timeout,
      tlsHostname: target.transport == TurnTransport.tls ? target.host : null,
    );
    final channel = _TurnChannel._(target, stream: stream);
    channel._subscription = stream.listen(
      channel._readStream,
      onError: channel._fail,
      onDone: channel._onDone,
    );
    return channel;
  }

  final _TurnTarget target;
  final StunUdpChannel? udp;
  final VerifiedDtlsSocket? dtls;
  StreamSubscription<Datagram>? _dtlsSubscription;
  final Socket? stream;
  StreamSubscription<Uint8List>? _subscription;
  final _pending = StunStreamBuffer();
  bool _raw = false;
  (Object, StackTrace)? _failure;
  void Function(Uint8List)? receive;
  void Function(Object, StackTrace)? fail;

  bool get isStream => stream != null;

  void _onDone() => _fail(
    const SocketException('diagnostic.turnServerClosed'),
    StackTrace.current,
  );

  void _fail(Object error, StackTrace stack) {
    _failure = (error, stack);
    fail?.call(error, stack);
  }

  void _readStream(Uint8List chunk) {
    if (_raw) {
      receive?.call(chunk);
      return;
    }
    _pending.add(chunk);
    while (!_raw && _pending.length >= 4) {
      final type = _pending.uint16(0);
      final length = _pending.uint16(2);
      final size = switch (type) {
        <= 0x3fff => stunFrameLength(type, length) ?? 0,
        <= 0x4fff => 4 + length,
        _ => 0,
      };
      if (size == 0) {
        _fail(
          const FormatException('diagnostic.invalidTurnFrameHeader'),
          StackTrace.current,
        );
        stream!.destroy();
        return;
      }
      final paddedSize = stunAlignedSize(size);
      if (paddedSize > _pending.length) break;
      receive?.call(_pending.take(size, paddedSize: paddedSize));
    }
    if (_raw && _pending.length != 0) {
      receive?.call(_pending.take(_pending.length));
    }
  }

  void send(Uint8List packet) {
    if (_failure case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
    if (udp case final socket?) {
      socket.send(packet, target.endpoint);
    } else if (dtls case final socket?) {
      unawaited(socket.send(packet).catchError(_fail));
    } else {
      stream!.add(packet);
    }
  }

  Future<void> close() async {
    stream?.destroy();
    await _subscription?.cancel();
    await _dtlsSubscription?.cancel();
    await udp?.close();
    await dtls?.close();
  }

  Future<StunDatagramReply?> exchange(
    StunTransactionRequest message,
    Duration timeout, {
    bool bindDataConnection = false,
  }) async {
    final result = Completer<StunDatagramReply?>();
    final method = ByteData.sublistView(message.bytes).getUint16(0);
    receive = (bytes) {
      if (result.isCompleted || !message.matches(bytes)) return;
      final reply = _decodeTurnReply(bytes, target.endpoint);
      if (reply != null &&
          (reply.type == (method | 0x0100) ||
              reply.type == (method | 0x0110))) {
        if (bindDataConnection && reply.success) {
          _raw = true;
        }
        result.complete(reply);
      }
    };
    fail = (error, stack) {
      if (!result.isCompleted) result.completeError(error, stack);
    };
    try {
      send(message.bytes);
      return await result.future.timeout(timeout, onTimeout: () => null);
    } finally {
      receive = null;
      fail = null;
    }
  }
}

class _TurnFailure implements Exception {
  const _TurnFailure(this.method, this.code);

  final int method;
  final int? code;

  @override
  String toString() => diagnosticToken('turnRequestFailed', [
    method.toRadixString(16),
    code?.toString() ?? '?',
  ]);
}

class _TurnAllocation {
  _TurnAllocation(this.channel, this.server, this.username, this.password);

  static Future<_TurnAllocation> open(
    _TurnTarget target,
    String username,
    String password,
    TurnAddressFamily relayFamily,
    TurnRelayTransport relayTransport,
  ) async {
    final channel = await _TurnChannel.open(target);
    final allocation = _TurnAllocation(
      channel,
      target.endpoint,
      username,
      password,
    );
    try {
      final reply = await allocation.request(
        _turnAllocate,
        (_) => {
          0x0019: Uint8List.fromList([
            relayTransport == TurnRelayTransport.udp ? 17 : 6,
            0,
            0,
            0,
          ]),
          _turnLifetime: stunUnsignedAttribute(120),
          if (relayFamily != TurnAddressFamily.auto)
            0x0017: Uint8List.fromList([
              relayFamily == TurnAddressFamily.ipv4 ? 1 : 2,
              0,
              0,
              0,
            ]),
        },
      );
      allocation._allocated = true;
      allocation.relay = reply.address(0x0016);
      if (allocation.relay == null || allocation.relay!.port == 0) {
        throw const FormatException('diagnostic.turnRelayAddressMissing');
      }
      final family = allocation.relay!.address.type;
      if ((relayFamily == TurnAddressFamily.ipv4 &&
              family != InternetAddressType.IPv4) ||
          (relayFamily == TurnAddressFamily.ipv6 &&
              family != InternetAddressType.IPv6)) {
        throw const FormatException('diagnostic.turnRelayFamilyMismatch');
      }
      allocation.initialLifetime = _lifetimeOf(reply);
      return allocation;
    } catch (_) {
      await allocation.close();
      rethrow;
    }
  }

  static Duration? _lifetimeOf(StunDatagramReply reply) {
    final value = reply.attribute(_turnLifetime);
    if (value == null || value.length != 4) return null;
    return Duration(seconds: ByteData.sublistView(value).getUint32(0));
  }

  final _TurnChannel channel;
  final StunEndpoint server;
  final String username;
  final String password;
  StunEndpoint? relay;
  Duration? initialLifetime;
  Uint8List? _realm;
  Uint8List? _nonce;
  Uint8List? _key;
  bool _allocated = false;

  Future<StunDatagramReply> request(
    int method,
    Map<int, Uint8List> Function(Uint8List) attributes, {
    int attempts = 3,
  }) async {
    for (var authAttempt = 0; authAttempt < 3; authAttempt++) {
      final transaction = _transactionId();
      final realm = _realm;
      final nonce = _nonce;
      final key = _key;
      final message = StunTransactionRequest(
        {
          ...attributes(transaction),
          if (realm != null && nonce != null) ...{
            0x0006: Uint8List.fromList(utf8.encode(username)),
            0x0014: realm,
            0x0015: nonce,
          },
        },
        fingerprint: true,
        type: method,
        transaction: transaction,
        integrityKey: key,
      );
      StunDatagramReply? reply;
      for (var attempt = 0; attempt < attempts && reply == null; attempt++) {
        reply = await channel.exchange(
          message,
          channel.isStream
              ? Duration(seconds: method == _turnConnect ? 40 : 5)
              : Duration(milliseconds: 500 << attempt),
          bindDataConnection: method == _turnConnectionBind,
        );
        if (channel.isStream) break;
      }
      if (reply == null) {
        throw SocketException(
          diagnosticToken('turnRequestTimedOut', [method.toRadixString(16)]),
        );
      }
      if (reply.success) {
        if (key == null || !_validIntegrity(reply, key)) {
          throw const FormatException('diagnostic.turnIntegrityFailed');
        }
        return reply;
      }

      final code = reply.errorCode;
      if ((code == 401 && key == null) || code == 438) {
        final nextRealm = reply.attribute(0x0014);
        final nextNonce = reply.attribute(0x0015);
        if (nextRealm == null ||
            nextRealm.isEmpty ||
            nextRealm.length > 763 ||
            nextNonce == null ||
            nextNonce.isEmpty ||
            nextNonce.length > 763) {
          throw const FormatException(
            'diagnostic.turnAuthenticationMissingChallenge',
          );
        }
        // The legacy MD5/SHA-1 credential profile interoperates with coturn.
        final realmText = utf8.decode(nextRealm);
        _realm = nextRealm;
        _nonce = nextNonce;
        _key = Uint8List.fromList(
          crypto.md5
              .convert(utf8.encode('$username:$realmText:$password'))
              .bytes,
        );
        continue;
      }

      throw _TurnFailure(method, code);
    }
    throw const SocketException('diagnostic.turnAuthenticationIncomplete');
  }

  Future<_TurnChannel> openTcpData(_TurnTarget target, Uint8List id) async {
    final data = await _TurnChannel.open(target);
    try {
      final binding = _TurnAllocation(data, server, username, password)
        .._realm = _realm
        .._nonce = _nonce
        .._key = _key;
      await binding.request(
        _turnConnectionBind,
        (_) => {_turnConnectionId: id},
      );
      return data;
    } catch (_) {
      await data.close();
      rethrow;
    }
  }

  Future<void> allow(StunEndpoint peer) async {
    await request(
      _turnPermission,
      (transaction) => {
        _turnPeerAddress: encodeStunXorAddress(peer, transaction),
      },
    );
  }

  Future<void> bind(StunEndpoint peer) async {
    await request(
      _turnChannelBind,
      (transaction) => {
        0x000c: stunUnsignedAttribute(_turnChannelNumber, port: true),
        _turnPeerAddress: encodeStunXorAddress(peer, transaction),
      },
    );
  }

  Uint8List sendIndication(StunEndpoint peer, Uint8List payload) {
    final transaction = _transactionId();
    return StunTransactionRequest(
      {
        _turnPeerAddress: encodeStunXorAddress(peer, transaction),
        _turnPayload: payload,
      },
      fingerprint: true,
      type: _turnSend,
      transaction: transaction,
    ).bytes;
  }

  Future<Duration?> refresh(int seconds, {int attempts = 3}) async {
    final reply = await request(
      _turnRefresh,
      (_) => {_turnLifetime: stunUnsignedAttribute(seconds)},
      attempts: attempts,
    );
    return _lifetimeOf(reply);
  }

  Future<bool> close() async {
    try {
      if (!_allocated) return false;
      _allocated = false;
      return await refresh(0, attempts: 2) == Duration.zero;
    } on _TurnFailure catch (error) {
      return error.code == 437;
    } on Exception {
      return false;
    } finally {
      await channel.close();
    }
  }
}

bool _validIntegrity(StunDatagramReply reply, Uint8List key) {
  final integrity = reply.attribute(0x0008);
  if (integrity == null || integrity.length != 20) return false;
  var offset = stunHeaderSize;
  for (final attribute in reply.message.attributes) {
    if (attribute.type == StunIntegrity.sha1.attribute) break;
    offset += 4 + stunAlignedSize(attribute.bytes.length);
  }
  final following = offset + 24;
  if (following != reply.wire.length &&
      (following + 8 != reply.wire.length ||
          ByteData.sublistView(reply.wire).getUint16(following) != 0x8028)) {
    return false;
  }
  return stunIntegrityMatches(
    reply.wire,
    offset,
    StunIntegrity.sha1,
    key,
    integrity,
  );
}
