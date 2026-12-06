part of '../stun.dart';

const defaultStunServer = 'stun:stun.l.google.com:19302';

Future<List<StunEndpoint>> _resolveUdp(
  String input,
  String scheme, {
  InternetAddressType type = InternetAddressType.any,
}) async {
  final value = input.trim();
  final prefix = RegExp('^$scheme:(?://)?', caseSensitive: false);
  final authority = value.replaceFirst(prefix, '');
  final uri = Uri.parse('udp://$authority');
  if (uri.host.isEmpty ||
      uri.path.isNotEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.fragment.isNotEmpty ||
      authority.endsWith(':') ||
      (uri.hasQuery && (scheme != 'turn' || uri.query != 'transport=udp'))) {
    throw FormatException('请输入 $scheme:host:port 形式的 UDP 服务地址。');
  }
  final port = uri.hasPort ? uri.port : 3478;
  RangeError.checkValueInInterval(port, 1, 65535, 'port');
  final addresses = await InternetAddress.lookup(
    uri.host,
    type: type,
  ).timeout(const Duration(seconds: 5));
  if (addresses.isEmpty) throw const SocketException('没有可用的服务端地址。');
  return [for (final address in addresses) (address: address, port: port)];
}

InternetAddress _wildcard(InternetAddressType family) =>
    family == InternetAddressType.IPv6
    ? InternetAddress.anyIPv6
    : InternetAddress.anyIPv4;

class BindingSample {
  const BindingSample({
    required this.time,
    required this.attempts,
    required this.sentBytes,
    required this.server,
    this.receivedBytes,
    this.elapsed,
    this.mapping,
    this.error,
  });

  final DateTime time;
  final int attempts;
  final int sentBytes;
  final int? receivedBytes;
  final String server;
  final Duration? elapsed;
  final String? mapping;
  final String? error;
  bool get succeeded => mapping != null;
  Duration? get firstAttemptRtt => succeeded && attempts == 1 ? elapsed : null;

  Map<String, Object?> toJson() => {
    'time': time.toIso8601String(),
    'server': server,
    'attempts': attempts,
    'sentBytes': sentBytes,
    'receivedBytes': receivedBytes,
    'elapsedMs': elapsed?.inMicroseconds == null
        ? null
        : elapsed!.inMicroseconds / 1000,
    'mapping': mapping,
    'error': error,
  };
}

/// One socket for the whole sampling session so local port changes do not
/// masquerade as NAT mapping changes.
class StunSamplingSession {
  StunSamplingSession._(this._channel, this._target);

  static Future<StunSamplingSession> open(
    String server, {
    InternetAddressType type = InternetAddressType.any,
    InternetAddress? source,
    int localPort = 0,
  }) async {
    RangeError.checkValueInInterval(localPort, 0, 65535, 'localPort');
    if (source != null &&
        type != InternetAddressType.any &&
        source.type != type) {
      throw const FormatException('本地源地址与选择的地址族不一致。');
    }
    final endpoints = await _resolveUdp(
      server,
      'stun',
      type: source?.type ?? type,
    );
    final target = endpoints.first;
    final channel = _UdpChannel(
      await RawDatagramSocket.bind(
        source ?? _wildcard(target.address.type),
        localPort,
      ),
    );
    return StunSamplingSession._(channel, target);
  }

  final _UdpChannel _channel;
  final StunEndpoint _target;
  bool _busy = false;
  int get localPort => _channel.port;

  Future<BindingSample> probe({
    int? padding,
    int attempts = 2,
    String? alternateServer,
  }) async {
    if (_busy) throw StateError('当前 socket 已有执行中的探测。');
    RangeError.checkValueInInterval(attempts, 1, 4, 'attempts');
    if (padding != null) {
      RangeError.checkValueInInterval(padding, 0, 65472, 'padding');
    }
    _busy = true;
    try {
      final target = alternateServer == null
          ? _target
          : (await _resolveUdp(
              alternateServer,
              'stun',
              type: _target.address.type,
            )).first;
      return await _probe(target, padding, attempts);
    } finally {
      _busy = false;
    }
  }

  Future<BindingSample> _probe(
    StunEndpoint target,
    int? padding,
    int attempts,
  ) async {
    final packet = _StunRequest({
      if (padding != null && padding > 0) _padding: Uint8List(padding),
    }, fingerprint: true);
    final time = DateTime.now();
    final clock = Stopwatch()..start();
    var sent = 0;
    BindingSample sample({_StunReply? reply, String? error}) => BindingSample(
      time: time,
      attempts: sent,
      sentBytes: packet.bytes.length,
      server: _endpointLabel(target),
      receivedBytes: reply?._bytes.length,
      elapsed: reply == null ? null : clock.elapsed,
      mapping: reply?.success == true && reply?.mapped != null
          ? _endpointLabel(reply!.mapped!)
          : null,
      error: error,
    );
    try {
      for (var i = 0; i < attempts; i++) {
        sent++;
        final reply = await _awaitReply(
          _channel,
          target,
          packet,
          timeout: Duration(milliseconds: 500 * (i + 1)),
        );
        if (reply != null) {
          return sample(
            reply: reply,
            error: reply.success && reply.mapped != null
                ? null
                : 'Binding 响应错误 ${reply.errorCode ?? "或缺少映射地址"}',
          );
        }
      }
      return sample(error: '超时');
    } on SocketException catch (error) {
      return sample(error: error.message);
    }
  }

  Future<void> close() => _channel.close();
}

Future<_StunReply?> _awaitReply(
  _UdpChannel channel,
  StunEndpoint target,
  _StunRequest request, {
  required Duration timeout,
}) async {
  final result = Completer<_StunReply>();
  channel.receive = (packet) {
    if (result.isCompleted ||
        (address: packet.address, port: packet.port) != target ||
        !request.matches(packet.data)) {
      return;
    }
    final reply = _StunReply.decode(packet);
    final method = ByteData.sublistView(request.bytes).getUint16(0);
    if (reply != null &&
        (reply.type == method | 0x0100 || reply.type == method | 0x0110)) {
      result.complete(reply);
    }
  };
  channel.fail = (error, stack) {
    if (!result.isCompleted) result.completeError(error, stack);
  };
  try {
    channel.send(request.bytes, target);
    return await result.future
        .then<_StunReply?>((reply) => reply)
        .timeout(timeout, onTimeout: () => null);
  } finally {
    channel.receive = null;
    channel.fail = null;
  }
}
