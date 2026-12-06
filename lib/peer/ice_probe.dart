import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'signaling_client.dart';

enum IcePathPolicy { direct, relay, automatic }

class IceProbe {
  IceProbe._(this._peer, this.isHost, this.policy, this.onChange) {
    _peer.onIceGatheringState = (state) {
      gatheringState = state.name;
      onChange();
    };
    _peer.onIceConnectionState = (state) {
      connectionState = state.name;
      onChange();
    };
    _peer.onIceCandidate = (candidate) {
      final value = candidate.candidate;
      if (value != null && value.isNotEmpty && _localCandidates.length < 32) {
        _localCandidates[value] = candidate;
        onChange();
      }
    };
    _peer.onDataChannel = _attachChannel;
  }

  static Future<IceProbe> open({
    required bool isHost,
    required IcePathPolicy policy,
    required String stunUri,
    required VoidCallback onChange,
    TurnCredentials? relay,
  }) async {
    if (policy == IcePathPolicy.relay && relay == null) {
      throw const FormatException('diagnostic.turnCredentialsRequired');
    }
    final peer = await createPeerConnection({
      'iceTransportPolicy': policy == IcePathPolicy.relay ? 'relay' : 'all',
      'iceServers': [
        if (policy != IcePathPolicy.relay)
          {
            'urls': [stunUri],
          },
        if (policy != IcePathPolicy.direct && relay != null)
          {
            'urls': relay.uris,
            'username': relay.username,
            'credential': relay.password,
          },
      ],
    });
    final probe = IceProbe._(peer, isHost, policy, onChange);
    try {
      if (isHost) {
        final options = RTCDataChannelInit()
          ..ordered = false
          ..maxRetransmits = 0;
        probe._attachChannel(
          await peer.createDataChannel('nat-diagnostics', options),
        );
        await probe._createOffer();
      }
      return probe;
    } catch (_) {
      await probe.close();
      rethrow;
    }
  }

  final RTCPeerConnection _peer;
  final bool isHost;
  final IcePathPolicy policy;
  final VoidCallback onChange;
  final Map<String, RTCIceCandidate> _localCandidates = {};
  final Map<String, RTCIceCandidate> _remoteCandidates = {};
  final Map<int, Stopwatch> _pending = {};
  final List<Duration> _samples = [];
  RTCSessionDescription? _localDescription;
  RTCSessionDescription? _remoteDescription;
  RTCDataChannel? _channel;
  Timer? _pulse;
  int _generation = 0;
  int _remoteRestartRequest = 0;
  int _restartRequest = 0;
  static const _loadFrames = 32;
  static const _loadFrameSize = 8192;
  final Map<int, Set<int>> _recentLoads = {};
  final Map<int, Stopwatch> _loadPending = {};
  int _lastLoad = 0;
  double? verifiedLoadBitsPerSecond;
  bool loadRunning = false;
  int _sent = 0;
  int received = 0;
  int acknowledged = 0;
  int outOfOrder = 0;
  int _lastReceived = 0;
  int _pingSequence = 0;
  bool _closed = false;
  String? gatheringState;
  String? connectionState;
  String? dataError;
  List<JsonObject> candidatePairs = [];

  List<String> get localCandidates => _localCandidates.keys.toList();
  List<String> get remoteCandidates => _remoteCandidates.keys.toList();
  List<Duration> get samples => List.unmodifiable(_samples);
  int get sent => _sent;
  int get pending => _pending.length;
  int get lost => _sent - acknowledged - pending;
  bool get dataReady =>
      _channel?.state == RTCDataChannelState.RTCDataChannelOpen;

  String? get signal {
    final description = _localDescription;
    if (description == null) return null;
    final base = <String, Object?>{
      'v': 1,
      'generation': _generation,
      'policy': policy.name,
      'restartRequest': _restartRequest,
      'type': description.type,
      'sdp': description.sdp,
    };
    final candidates = <Object?>[];
    for (final candidate in _localCandidates.values) {
      candidates.add({
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
      if (utf8.encode(jsonEncode({...base, 'candidates': candidates})).length >
          16 * 1024) {
        candidates.removeLast();
        break;
      }
    }
    return jsonEncode({...base, 'candidates': candidates});
  }

  Future<void> _createOffer({bool restart = false}) async {
    _localDescription = await _peer.createOffer(
      restart ? {'iceRestart': true} : {},
    );
    await _peer.setLocalDescription(_localDescription!);
  }

  Future<void> restart() async {
    if (_closed) return;
    if (!isHost) {
      if (_localDescription != null) _restartRequest++;
      onChange();
      return;
    }
    _generation++;
    _localCandidates.clear();
    _remoteCandidates.clear();
    _remoteDescription = null;
    await _createOffer(restart: true);
    onChange();
  }

  Future<void> applySignal(String code) async {
    final message = jsonDecode(code);
    if (message is! JsonObject ||
        message['v'] != 1 ||
        message['sdp'] is! String ||
        message['generation'] is! int ||
        message['type'] != (isHost ? 'answer' : 'offer') ||
        message['candidates'] is! List) {
      throw const FormatException('diagnostic.invalidIceDescription');
    }
    if (message['policy'] != policy.name) {
      throw const FormatException('diagnostic.icePolicyMismatch');
    }
    final generation = message['generation'] as int;
    if (generation < _generation || (isHost && generation != _generation)) {
      return;
    }
    if (generation > _generation) {
      _generation = generation;
      _localCandidates.clear();
      _remoteCandidates.clear();
      _remoteDescription = null;
    }
    if (_remoteDescription == null) {
      final description = RTCSessionDescription(
        message['sdp'] as String,
        message['type'] as String,
      );
      await _peer.setRemoteDescription(description);
      _remoteDescription = description;
      if (!isHost) {
        _localDescription = await _peer.createAnswer();
        await _peer.setLocalDescription(_localDescription!);
      }
    }
    for (final item in (message['candidates'] as List).take(32)) {
      if (item is! JsonObject || item['candidate'] is! String) continue;
      final value = item['candidate'] as String;
      if (_remoteCandidates.containsKey(value)) continue;
      final candidate = RTCIceCandidate(
        value,
        item['sdpMid'] as String?,
        item['sdpMLineIndex'] as int?,
      );
      await _peer.addCandidate(candidate);
      _remoteCandidates[value] = candidate;
    }
    final request = message['restartRequest'];
    if (isHost && request is int && request > _remoteRestartRequest) {
      _remoteRestartRequest = request;
      await restart();
    }
    onChange();
  }

  Future<void> refreshStats() async {
    if (_closed) return;
    final reports = await _peer.getStats();
    final byID = {for (final report in reports) report.id: report};
    final selected = {
      for (final report in reports)
        if (report.type == 'transport')
          report.values['selectedCandidatePairId'],
    };
    JsonObject? candidate(Object? id) {
      final report = byID[id];
      if (report == null) return null;
      return {
        for (final key in [
          'candidateType',
          'address',
          'ip',
          'port',
          'protocol',
          'relayProtocol',
        ])
          if (report.values[key] != null) key: report.values[key],
      };
    }

    candidatePairs = [
      for (final report in reports)
        if (report.type == 'candidate-pair')
          {
            'id': report.id,
            'state': report.values['state'],
            'nominated': report.values['nominated'],
            'selected':
                selected.contains(report.id) ||
                report.values['selected'] == true,
            'requestsSent': report.values['requestsSent'],
            'responsesReceived': report.values['responsesReceived'],
            'roundTripTime': report.values['currentRoundTripTime'],
            'bytesSent': report.values['bytesSent'],
            'bytesReceived': report.values['bytesReceived'],
            'local': candidate(report.values['localCandidateId']),
            'remote': candidate(report.values['remoteCandidateId']),
          },
    ];
    onChange();
  }

  void _attachChannel(RTCDataChannel channel) {
    _pulse?.cancel();
    _channel = channel;
    channel.onDataChannelState = (state) {
      if (state == RTCDataChannelState.RTCDataChannelOpen) {
        _pulse ??= Timer.periodic(
          const Duration(milliseconds: 750),
          (_) => unawaited(_sendPing(channel)),
        );
      } else if (state == RTCDataChannelState.RTCDataChannelClosed) {
        _pulse?.cancel();
        _pulse = null;
      }
      onChange();
    };
    channel.onMessage = (message) {
      if (message.isBinary) {
        _receiveLoad(channel, message.binary);
        return;
      }
      if (message.text.length > 24) return;
      final parts = message.text.split(':');
      if (parts.length != 2) return;
      final number = int.tryParse(parts[1]);
      if (number == null || number < 1) return;
      if (parts[0] == 'q') {
        received++;
        if (number < _lastReceived) {
          outOfOrder++;
        } else {
          _lastReceived = number;
        }
        unawaited(_send(channel, 'a:$number'));
      } else if (parts[0] == 'load') {
        final watch = _loadPending.remove(number);
        if (watch != null) {
          final elapsed = watch.elapsedMicroseconds;
          if (elapsed > 0) {
            verifiedLoadBitsPerSecond =
                (_loadFrames * _loadFrameSize * 8 * 1000000) / elapsed;
          }
          loadRunning = false;
        }
      } else if (parts[0] == 'a') {
        final watch = _pending.remove(number);
        if (watch != null) {
          acknowledged++;
          if (_samples.length == 120) _samples.removeAt(0);
          _samples.add(watch.elapsed);
        }
      }
      onChange();
    };
    if (channel.state == RTCDataChannelState.RTCDataChannelOpen) {
      channel.onDataChannelState!(RTCDataChannelState.RTCDataChannelOpen);
    }
  }

  void _receiveLoad(RTCDataChannel channel, Uint8List bytes) {
    if (bytes.length != _loadFrameSize) return;
    final header = ByteData.sublistView(bytes, 0, 8);
    final run = header.getUint32(0);
    final index = header.getUint32(4);
    if (run == 0 || index >= _loadFrames) return;
    final frames = _recentLoads.putIfAbsent(run, () => <int>{});
    // Bounded memory even when the remote sends incomplete samples.
    if (_recentLoads.length > 8) _recentLoads.remove(_recentLoads.keys.first);
    frames.add(index);
    if (frames.length == _loadFrames) {
      unawaited(_send(channel, 'load:$run'));
    }
  }

  Future<void> sampleLoad() async {
    final channel = _channel;
    if (channel == null || !dataReady || loadRunning) return;
    dataError = null;
    final run = ++_lastLoad;
    final watch = Stopwatch()..start();
    _loadPending[run] = watch;
    loadRunning = true;
    verifiedLoadBitsPerSecond = null;
    onChange();
    try {
      for (var index = 0; index < _loadFrames && !_closed; index++) {
        final bytes = Uint8List(_loadFrameSize);
        ByteData.sublistView(bytes, 0, 8)
          ..setUint32(0, run)
          ..setUint32(4, index);
        await channel.send(RTCDataChannelMessage.fromBinary(bytes));
      }
      await Future<void>.delayed(const Duration(seconds: 3));
    } catch (_) {
      dataError = 'diagnostic.iceThroughputNotSent';
    } finally {
      if (_loadPending.remove(run) != null) {
        loadRunning = false;
        if (!_closed) dataError = 'diagnostic.iceThroughputAckIncomplete';
      }
      if (!_closed) onChange();
    }
  }

  Future<void> _send(RTCDataChannel channel, String message) async {
    try {
      await channel.send(RTCDataChannelMessage(message));
    } catch (error) {
      if (!_closed) {
        dataError = 'diagnostic.iceDataSendFailed';
        onChange();
      }
    }
  }

  Future<void> _sendPing(RTCDataChannel channel) async {
    if (_closed || !dataReady) return;
    _pending.removeWhere(
      (_, watch) => watch.elapsed >= const Duration(seconds: 2),
    );
    final number = ++_pingSequence;
    _pending[number] = Stopwatch()..start();
    _sent++;
    await _send(channel, 'q:$number');
    onChange();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _pulse?.cancel();
    try {
      await _channel?.close();
    } finally {
      try {
        await _peer.close();
      } finally {
        await _peer.dispose();
      }
    }
  }
}

typedef VoidCallback = void Function();
