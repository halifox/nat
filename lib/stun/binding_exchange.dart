import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../protocol/stun_datagram.dart';
import '../protocol/stun_message.dart';
import 'stun_packet.dart';

Future<List<StunEndpoint>> resolveStunUdp(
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
    throw FormatException(diagnosticToken('udpAddressRequired', [scheme]));
  }
  final port = uri.hasPort ? uri.port : 3478;
  RangeError.checkValueInInterval(port, 1, 65535, 'port');
  final addresses = await InternetAddress.lookup(
    uri.host,
    type: type,
  ).timeout(const Duration(seconds: 5));
  if (addresses.isEmpty) {
    throw const SocketException('diagnostic.noUsableServerAddress');
  }
  return [for (final address in addresses) (address: address, port: port)];
}

InternetAddress wildcardAddress(InternetAddressType family) =>
    family == InternetAddressType.IPv6
    ? InternetAddress.anyIPv6
    : InternetAddress.anyIPv4;

Future<StunDatagramReply?> awaitBindingReply(
  StunUdpChannel channel,
  StunEndpoint target,
  StunTransactionRequest request, {
  required Duration timeout,
}) async {
  final result = Completer<StunDatagramReply>();
  channel.receive = (packet) {
    if (result.isCompleted ||
        (address: packet.address, port: packet.port) != target ||
        !request.matches(packet.data)) {
      return;
    }
    final reply = StunDatagramReply.decode(packet);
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
        .then<StunDatagramReply?>((reply) => reply)
        .timeout(timeout, onTimeout: () => null);
  } finally {
    channel.receive = null;
    channel.fail = null;
  }
}
