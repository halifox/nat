import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../protocol/stun_message.dart';
import 'stun_packet.dart';
import '../protocol/stun_datagram.dart';
import 'binding_exchange.dart';

typedef _DirectCandidate = ({String path, StunEndpoint endpoint});

class DirectProbeResult {
  const DirectProbeResult(this.path, this.endpoint, this.roundTrip);
  final String path;
  final String endpoint;
  final Duration? roundTrip;
}

class DirectProbeSession {
  DirectProbeSession._(this._channels, this._candidates, this.notices);

  static Future<DirectProbeSession> open(String stunServer) async {
    final channels = <InternetAddressType, StunUdpChannel>{};
    final candidates = <_DirectCandidate>[];
    final notices = <String>[];
    try {
      final interfaces = await NetworkInterface.list(includeLoopback: false);
      for (final family in [
        InternetAddressType.IPv4,
        InternetAddressType.IPv6,
      ]) {
        try {
          final channel = StunUdpChannel(
            await RawDatagramSocket.bind(wildcardAddress(family), 0),
          );
          channels[family] = channel;
          for (final address in interfaces.expand(
            (interface) => interface.addresses,
          )) {
            if (address.type != family || address.isLinkLocal) continue;
            candidates.add((
              path: family == InternetAddressType.IPv4 ? 'diagnostic.directLanV4' : 'diagnostic.directInterfaceV6',
              endpoint: (address: address, port: channel.port),
            ));
          }
          try {
            final target = (await resolveStunUdp(
              stunServer,
              'stun',
              type: family,
            )).first;
            final reply = await awaitBindingReply(
              channel,
              target,
              StunTransactionRequest({}, fingerprint: true),
              timeout: const Duration(seconds: 2),
            );
            if (reply?.success == true && reply?.mapped != null) {
              candidates.add((
                path: family == InternetAddressType.IPv4
                    ? 'diagnostic.directMappedV4'
                    : 'diagnostic.directMappedV6',
                endpoint: reply!.mapped!,
              ));
            } else {
              notices.add(
                diagnosticToken('directMappingUnavailable', [family.name]),
              );
            }
          } catch (error) {
            notices.add('${family.name} STUN：$error');
          }
        } on SocketException catch (error) {
          notices.add('${family.name}：${error.message}');
        }
      }
      if (candidates.isEmpty) throw StateError('diagnostic.noDirectCandidate');
      return DirectProbeSession._(
        channels,
        candidates.toSet().take(16).toList(),
        notices,
      );
    } catch (_) {
      for (final channel in channels.values) {
        await channel.close();
      }
      rethrow;
    }
  }

  final Map<InternetAddressType, StunUdpChannel> _channels;
  final List<_DirectCandidate> _candidates;
  final List<String> notices;
  final String _token = newProbeToken();
  bool _closed = false;
  bool _running = false;

  String get code => base64Url.encode(
    utf8.encode(
      jsonEncode({
        'v': 1,
        'token': _token,
        'endpoints': [
          for (final candidate in _candidates)
            [
              candidate.path,
              candidate.endpoint.address.address,
              candidate.endpoint.port,
            ],
        ],
      }),
    ),
  );

  Future<List<DirectProbeResult>> test(String peerCode) async {
    if (_closed || _running) {
      throw StateError('diagnostic.directSessionUnavailable');
    }
    if (peerCode.length > 4096) {
      throw const FormatException('diagnostic.invalidDirectCode');
    }
    final peer = jsonDecode(utf8.decode(base64Url.decode(peerCode.trim())));
    if (peer is! Map ||
        peer['v'] != 1 ||
        peer['token'] is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{24}$').hasMatch(peer['token'] as String) ||
        peer['token'] == _token ||
        peer['endpoints'] is! List) {
      throw const FormatException('diagnostic.peerDirectCodeRequired');
    }
    final token = peer['token'] as String;
    final endpoints = peer['endpoints'] as List;
    if (endpoints.isEmpty || endpoints.length > 16) {
      throw const FormatException('diagnostic.invalidDirectCandidateCount');
    }
    final candidates = <_DirectCandidate>[];
    for (final entry in endpoints) {
      if (entry is! List ||
          entry.length != 3 ||
          entry[0] is! String ||
          (entry[0] as String).length > 32 ||
          entry[1] is! String ||
          entry[2] is! int ||
          (entry[2] as int) < 1 ||
          (entry[2] as int) > 65535) {
        throw const FormatException('diagnostic.invalidDirectEndpoint');
      }
      final address = InternetAddress.tryParse(entry[1] as String);
      if (address == null ||
          address.isMulticast ||
          address.isLinkLocal ||
          address == InternetAddress.anyIPv4 ||
          address == InternetAddress.anyIPv6 ||
          address.address == '255.255.255.255') {
        throw const FormatException('diagnostic.invalidDirectAddress');
      }
      candidates.add((
        path: entry[0] as String,
        endpoint: (address: address, port: entry[2] as int),
      ));
    }

    _running = true;
    final clocks = <String, ({int index, Stopwatch clock})>{};
    final confirmed = <int, Duration>{};
    Uint8List message(String kind, String id) =>
        Uint8List.fromList(utf8.encode('NAT1:$kind:$_token:$token:$id'));

    for (final channel in _channels.values) {
      channel.receive = (packet) {
        if (packet.data.length > 100) return;
        final parts = ascii.decode(packet.data, allowInvalid: true).split(':');
        if (parts.length != 5 ||
            parts[0] != 'NAT1' ||
            parts[2] != token ||
            parts[3] != _token ||
            !RegExp(r'^[A-Za-z0-9_-]{24}$').hasMatch(parts[4])) {
          return;
        }
        if (parts[1] == 'probe') {
          try {
            channel.send(message('ack', parts[4]), (
              address: packet.address,
              port: packet.port,
            ));
          } on SocketException {
            /* An unavailable return path remains unconfirmed. */
          }
        } else if (parts[1] == 'ack') {
          final sent = clocks.remove(parts[4]);
          if (sent != null) {
            final previous = confirmed[sent.index];
            final rtt = sent.clock.elapsed;
            if (previous == null || rtt < previous) confirmed[sent.index] = rtt;
          }
        }
      };
    }
    try {
      // Send from the same sockets that acquired the advertised mappings.
      for (var round = 0; round < 12 && !_closed; round++) {
        for (final (index, candidate) in candidates.indexed) {
          final channel = _channels[candidate.endpoint.address.type];
          if (channel == null || confirmed.containsKey(index)) continue;
          final id = newProbeToken();
          clocks[id] = (index: index, clock: Stopwatch()..start());
          try {
            channel.send(message('probe', id), candidate.endpoint);
          } on SocketException {
            clocks.remove(id);
          }
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      return [
        for (final (index, candidate) in candidates.indexed)
          DirectProbeResult(
            candidate.path,
            endpointText(candidate.endpoint),
            confirmed[index],
          ),
      ];
    } finally {
      for (final channel in _channels.values) {
        channel.receive = null;
      }
      _running = false;
    }
  }

  Future<void> close() async {
    _closed = true;
    for (final channel in _channels.values) {
      await channel.close();
    }
  }
}
