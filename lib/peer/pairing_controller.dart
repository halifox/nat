import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:nat_tester/stun.dart';

import 'ice_probe.dart';
import 'signaling_client.dart';

enum PairMethod { ice, udp }

class PairingController extends ChangeNotifier {
  PairingSession? session;
  IceProbe? ice;
  DirectProbeSession? _udp;
  SignalingClient? _client;
  bool _disposed = false;
  bool _restartRequested = false;
  bool busy = false;
  bool joined = false;
  String? error;
  List<DirectProbeResult> udpResults = [];
  final List<String> _events = [];
  List<String> get events => List.unmodifiable(_events);

  void restartIce() {
    _restartRequested = true;
  }

  void _update() {
    if (!_disposed) notifyListeners();
  }

  void _record(String text) {
    if (_events.length == 100) _events.removeAt(0);
    final timestamp = DateTime.now().toLocal().toIso8601String().substring(
      11,
      19,
    );
    _events.add('$timestamp  $text');
    _update();
  }

  Future<void> start({
    required String server,
    required String stun,
    required PairMethod method,
    required IcePathPolicy policy,
    String? invite,
  }) async {
    if (busy) return;
    error = null;
    session = null;
    ice = null;
    udpResults = [];
    _events.clear();
    joined = false;
    _restartRequested = false;
    busy = true;
    _update();
    SignalingClient? client;
    PairingSession? active;
    try {
      client = SignalingClient(server);
      _client = client;
      active = invite == null
          ? await client.create()
          : await client.join(invite);
      if (_client != client) return;
      session = active;
      _record(active.isHost ? '已创建会话，等待对端加入。' : '已加入会话。');
      if (method == PairMethod.udp) {
        final probe = await DirectProbeSession.open(stun);
        if (_client != client) {
          await probe.close();
          return;
        }
        _udp = probe;
        for (final notice in probe.notices) {
          _record(notice);
        }
        await client.publish(active, probe.code);
        await client.ready(active);
        await _runUdp(client, active, probe);
      } else {
        TurnCredentials? relay;
        if (policy != IcePathPolicy.direct) {
          try {
            relay = await client.turn(active);
          } on SignalingException catch (failure) {
            if (policy == IcePathPolicy.relay ||
                (failure.statusCode != 404 && failure.statusCode != 503)) {
              rethrow;
            }
            _record('服务未配置 TURN，本次仅使用可用的直连候选。');
          }
        }
        final probe = await IceProbe.open(
          isHost: active.isHost,
          policy: policy,
          stunUri: stun,
          relay: relay,
          onChange: _update,
        );
        if (_client != client) {
          await probe.close();
          return;
        }
        ice = probe;
        _update();
        await _runIce(client, active, probe);
      }
    } catch (failure) {
      if (_client == client && !_disposed) {
        error = failure.toString();
        _record('联测中断。');
      }
    } finally {
      if (identical(_client, client)) {
        if (client != null && active != null) {
          try {
            await client.end(active);
          } catch (_) {
            // Expiry also releases the server-side session.
          }
        }
        client?.close();
        _client = null;
        await _closeTransports();
        busy = false;
        _update();
      }
    }
  }

  Future<PairingSnapshot?> _snapshot(
    SignalingClient client,
    PairingSession active,
  ) async {
    final snapshot = await client.status(active);
    if (!joined && snapshot.joined) {
      joined = true;
      _record('两台设备已配对。');
    }
    if (snapshot.closed) {
      _record('会话已结束。');
      return null;
    }
    return snapshot;
  }

  Future<void> _runUdp(
    SignalingClient client,
    PairingSession active,
    DirectProbeSession probe,
  ) async {
    while (_client == client && DateTime.now().isBefore(active.expiresAt)) {
      final snapshot = await _snapshot(client, active);
      if (snapshot == null) return;
      final code = snapshot.peerCode;
      final startAt = snapshot.startAt;
      if (code != null && startAt != null) {
        final delay = startAt.difference(DateTime.now());
        if (delay > Duration.zero && delay < const Duration(seconds: 15)) {
          await Future<void>.delayed(delay);
        }
        if (_client != client) return;
        _record('开始协调 UDP 收发。');
        final results = await probe.test(code);
        if (_client == client) {
          udpResults = results;
          _record('UDP 联测结束。');
        }
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
    if (_client == client) _record('联测会话已过期。');
  }

  Future<void> _runIce(
    SignalingClient client,
    PairingSession active,
    IceProbe probe,
  ) async {
    String? local;
    String? remote;
    String? connectionState;
    String? fingerprint;
    var snapshots = 0;
    var failures = 0;
    while (_client == client && DateTime.now().isBefore(active.expiresAt)) {
      try {
        if (_restartRequested) {
          _restartRequested = false;
          await probe.restart();
          _record('已发起 ICE 重启。');
        }
        final signal = probe.signal;
        if (signal != null && signal != local) {
          await client.publish(active, signal);
          local = signal;
        }
        final snapshot = await _snapshot(client, active);
        if (snapshot == null) return;
        final code = snapshot.peerCode;
        if (code != null && code != remote) {
          await probe.applySignal(code);
          remote = code;
        }
        if (probe.connectionState != connectionState) {
          connectionState = probe.connectionState;
          if (connectionState != null) _record('ICE $connectionState');
        }
        if (snapshots++ % 3 == 0) {
          try {
            await probe.refreshStats();
          } catch (_) {
            if (snapshots == 1) _record('平台未返回 ICE 统计。');
          }
          final updatedFingerprint = await _networkFingerprint();
          if (updatedFingerprint != null) {
            if (joined &&
                fingerprint != null &&
                updatedFingerprint != fingerprint) {
              _restartRequested = true;
              _record('本地地址发生变化，正在准备重新收集候选。');
            }
            fingerprint = updatedFingerprint;
          }
        }
        if (failures > 0) _record('已恢复信令连接。');
        failures = 0;
      } on SignalingException catch (failure) {
        if (failure.statusCode < 500 || ++failures > 3) rethrow;
      } on TimeoutException {
        if (++failures > 3) rethrow;
      } on SocketException {
        if (++failures > 3) rethrow;
      }
      if (failures == 1) _record('信令暂时不可用，正在重试。');
      await Future<void>.delayed(const Duration(milliseconds: 650));
    }
    if (_client == client) _record('联测会话已过期。');
  }

  Future<String?> _networkFingerprint() async {
    try {
      final interfaces = await NetworkInterface.list(includeLinkLocal: false);
      final addresses = [
        for (final interface in interfaces)
          for (final address in interface.addresses)
            '${interface.name}:${address.address}',
      ]..sort();
      return addresses.join('|');
    } on SocketException {
      return null;
    }
  }

  Future<void> stop() async {
    final client = _client;
    final current = session;
    _client = null;
    if (client != null) {
      if (current != null) {
        try {
          await client.end(current).timeout(const Duration(seconds: 2));
        } catch (_) {
          // Session expiry also handles missed stop requests.
        }
      }
      client.close();
    }
    await _closeTransports();
    busy = false;
    _update();
  }

  Future<void> _closeTransports() async {
    try {
      await _udp?.close();
    } catch (_) {
      _record('UDP 传输清理未完成。');
    } finally {
      _udp = null;
    }
    try {
      await ice?.close();
    } catch (_) {
      _record('ICE 传输清理未完成。');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop());
    super.dispose();
  }
}
