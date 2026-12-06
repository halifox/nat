import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import '../protocol/stun_message.dart';
import 'stun_packet.dart';
import '../protocol/stun_datagram.dart';
import 'binding_exchange.dart';

const defaultStunServer = 'stun:stun.l.google.com:19302';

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
      throw const FormatException('diagnostic.monitorSourceFamilyMismatch');
    }
    final endpoints = await resolveStunUdp(
      server,
      'stun',
      type: source?.type ?? type,
    );
    final target = endpoints.first;
    final channel = StunUdpChannel(
      await RawDatagramSocket.bind(
        source ?? wildcardAddress(target.address.type),
        localPort,
      ),
    );
    return StunSamplingSession._(channel, target);
  }

  final StunUdpChannel _channel;
  final StunEndpoint _target;
  bool _busy = false;
  int get localPort => _channel.port;

  Future<BindingSample> probe({
    int? padding,
    int attempts = 2,
    String? alternateServer,
  }) async {
    if (_busy) throw StateError('diagnostic.monitorAlreadyBusy');
    RangeError.checkValueInInterval(attempts, 1, 4, 'attempts');
    if (padding != null) {
      RangeError.checkValueInInterval(padding, 0, 65472, 'padding');
    }
    _busy = true;
    try {
      final target = alternateServer == null
          ? _target
          : (await resolveStunUdp(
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
    final packet = StunTransactionRequest({
      if (padding != null && padding > 0)
        stunPaddingAttribute: Uint8List(padding),
    }, fingerprint: true);
    final time = DateTime.now();
    final clock = Stopwatch()..start();
    var sent = 0;
    BindingSample sample({StunDatagramReply? reply, String? error}) =>
        BindingSample(
          time: time,
          attempts: sent,
          sentBytes: packet.bytes.length,
          server: endpointText(target),
          receivedBytes: reply?.wire.length,
          elapsed: reply == null ? null : clock.elapsed,
          mapping: reply?.success == true && reply?.mapped != null
              ? endpointText(reply!.mapped!)
              : null,
          error: error,
        );
    try {
      for (var i = 0; i < attempts; i++) {
        sent++;
        final reply = await awaitBindingReply(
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
                : diagnosticToken('bindingReplyError', [reply.errorCode?.toString() ?? 'diagnostic.noMappedBindingAddress']),
          );
        }
      }
      return sample(error: 'timeout');
    } on SocketException catch (error) {
      return sample(error: error.message);
    }
  }

  Future<void> close() => _channel.close();
}
