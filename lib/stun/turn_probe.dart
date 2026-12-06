part of '../stun.dart';

const _turnAllocate = 0x0003;
const _turnRefresh = 0x0004;
const _turnPermission = 0x0008;
const _turnSend = 0x0016;
const _turnData = 0x0017;

class TurnProbeResult {
  const TurnProbeResult(
    this.server,
    this.firstRelay,
    this.secondRelay,
    this.roundTrip,
  );
  final String server;
  final String firstRelay;
  final String secondRelay;
  final Duration roundTrip;
}

/// Tests UDP TURN using two independent allocations. The second relay returns
/// the original test bytes, so success requires data to cross both directions.
Future<TurnProbeResult> probeTurn(
  String server,
  String username,
  String password, {
  void Function(String)? onLog,
}) async {
  if (username.trim().isEmpty ||
      password.isEmpty ||
      utf8.encode(username).length > 512 ||
      password.length > 4096) {
    throw const FormatException('请输入有效的 TURN 用户名和密码。');
  }
  final target = (await _resolveUdp(server, 'turn')).first;
  final first = await _TurnAllocation.open(target, username, password);
  try {
    onLog?.call('已分配第一个中继 ${_endpointLabel(first.relay!)}');
    final second = await _TurnAllocation.open(target, username, password);
    try {
      onLog?.call('已分配第二个中继 ${_endpointLabel(second.relay!)}');
      await first.allow(second.relay!);
      await second.allow(first.relay!);
      onLog?.call('双方权限已建立，开始双向中继收发。');
      final payload = Uint8List.fromList(utf8.encode(_probeToken()));
      final clock = Stopwatch()..start();
      await _relayData(first, second, payload);
      await _relayData(second, first, payload);
      return TurnProbeResult(
        _endpointLabel(target),
        _endpointLabel(first.relay!),
        _endpointLabel(second.relay!),
        clock.elapsed,
      );
    } finally {
      await second.close();
    }
  } finally {
    await first.close();
  }
}

Future<void> _relayData(
  _TurnAllocation sender,
  _TurnAllocation receiver,
  Uint8List payload,
) async {
  final result = Completer<void>();
  receiver.channel.receive = (packet) {
    if (result.isCompleted ||
        (address: packet.address, port: packet.port) != receiver.server) {
      return;
    }
    final reply = _StunReply.decode(packet);
    if (reply?.type != _turnData || reply?.address(0x0012) != sender.relay) {
      return;
    }
    final data = reply?._attributes[0x0013];
    if (data == null || data.length != payload.length) return;
    for (var i = 0; i < data.length; i++) {
      if (data[i] != payload[i]) return;
    }
    result.complete();
  };
  receiver.channel.fail = (error, stack) {
    if (!result.isCompleted) result.completeError(error, stack);
  };
  try {
    for (var i = 0; i < 3; i++) {
      final transaction = _transactionId();
      sender.channel.send(
        _StunRequest(
          {
            0x0012: _encodeTurnAddress(receiver.relay!, transaction),
            0x0013: payload,
          },
          fingerprint: true,
          type: _turnSend,
          transaction: transaction,
        ).bytes,
        sender.server,
      );
      final arrived = await result.future
          .then((_) => true)
          .timeout(const Duration(milliseconds: 800), onTimeout: () => false);
      if (arrived) return;
    }
    throw const SocketException('已建立 TURN 权限，但未收到匹配的中继数据。');
  } finally {
    receiver.channel.receive = null;
    receiver.channel.fail = null;
  }
}

Uint8List _transactionId() =>
    Uint8List.fromList(List.generate(12, (_) => _secureRandom.nextInt(256)));

Uint8List _encodeTurnAddress(StunEndpoint endpoint, Uint8List transaction) {
  final raw = endpoint.address.rawAddress;
  final mask = ByteData(4)..setUint32(0, _magicCookie);
  final key = [...mask.buffer.asUint8List(), ...transaction];
  final output = Uint8List(4 + raw.length);
  ByteData.sublistView(output)
    ..setUint16(0, raw.length == 4 ? 1 : 2)
    ..setUint16(2, endpoint.port ^ (_magicCookie >>> 16));
  for (var i = 0; i < raw.length; i++) {
    output[4 + i] = raw[i] ^ key[i];
  }
  return output;
}

class _TurnAllocation {
  _TurnAllocation(this.channel, this.server, this.username, this.password);

  static Future<_TurnAllocation> open(
    StunEndpoint server,
    String username,
    String password,
  ) async {
    final channel = _UdpChannel(
      await RawDatagramSocket.bind(_wildcard(server.address.type), 0),
    );
    final allocation = _TurnAllocation(channel, server, username, password);
    try {
      final reply = await allocation.request(
        _turnAllocate,
        (_) => {
          0x0019: Uint8List.fromList([17, 0, 0, 0]),
          0x000d: _unsignedAttribute(120),
        },
      );
      allocation._allocated = true;
      allocation.relay = reply.address(0x0016);
      if (allocation.relay == null || allocation.relay!.port == 0) {
        throw const FormatException('TURN Allocate 响应缺少有效的中继地址。');
      }
      return allocation;
    } catch (_) {
      await allocation.close();
      rethrow;
    }
  }

  final _UdpChannel channel;
  final StunEndpoint server;
  final String username;
  final String password;
  StunEndpoint? relay;
  Uint8List? _realm;
  Uint8List? _nonce;
  Uint8List? _key;
  bool _allocated = false;

  Future<_StunReply> request(
    int method,
    Map<int, Uint8List> Function(Uint8List) attributes, {
    int attempts = 3,
  }) async {
    for (var authAttempt = 0; authAttempt < 3; authAttempt++) {
      final transaction = _transactionId();
      final realm = _realm;
      final nonce = _nonce;
      final key = _key;
      final message = _StunRequest(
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
      _StunReply? reply;
      for (var attempt = 0; attempt < attempts && reply == null; attempt++) {
        reply = await _awaitReply(
          channel,
          server,
          message,
          timeout: Duration(milliseconds: 400 << attempt),
        );
      }
      if (reply == null) {
        throw SocketException('TURN 请求 0x${method.toRadixString(16)} 超时。');
      }
      if (reply.success) {
        if (key != null && !_validIntegrity(reply, key)) {
          throw const FormatException('TURN 响应完整性校验失败。');
        }
        return reply;
      }

      final code = reply.errorCode;
      if ((code == 401 && key == null) || code == 438) {
        final nextRealm = reply._attributes[0x0014];
        final nextNonce = reply._attributes[0x0015];
        if (nextRealm == null ||
            nextRealm.isEmpty ||
            nextRealm.length > 763 ||
            nextNonce == null ||
            nextNonce.isEmpty ||
            nextNonce.length > 763) {
          throw const FormatException('TURN 认证响应缺少有效的 REALM 或 NONCE。');
        }
        // The standard legacy MD5/SHA-1 credential profile used by coturn.
        final realmText = utf8.decode(nextRealm);
        _realm = nextRealm;
        _nonce = nextNonce;
        _key = _md5(utf8.encode('$username:$realmText:$password'));
        continue;
      }

      throw SocketException('TURN 请求失败，错误码 ${code ?? "未知"}。');
    }
    throw const SocketException('TURN 认证没有完成。');
  }

  Future<void> allow(StunEndpoint peer) async {
    await request(
      _turnPermission,
      (transaction) => {0x0012: _encodeTurnAddress(peer, transaction)},
    );
  }

  Future<void> close() async {
    try {
      if (_allocated) {
        await request(
          _turnRefresh,
          (_) => {0x000d: _unsignedAttribute(0)},
          attempts: 1,
        );
      }
    } catch (_) {
      // Closing the socket still leaves the server's short allocation expiry.
    } finally {
      await channel.close();
    }
  }
}
