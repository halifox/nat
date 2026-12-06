import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'stun_transport.dart';

class StunSrvRecord {
  const StunSrvRecord(this.host, this.port, this.priority, this.weight);

  final String host;
  final int port;
  final int priority;
  final int weight;

  String get authority => '$host:$port';

  String get label => diagnosticToken('srvRecordDisplay', [
    authority,
    priority.toString(),
    weight.toString(),
  ]);
}

Future<List<StunSrvRecord>> lookupStunSrv({
  required String host,
  required StunTransport transport,
  required Uri resolver,
  required Duration timeout,
}) async {
  if (resolver.scheme != 'https' ||
      resolver.host.isEmpty ||
      resolver.userInfo.isNotEmpty ||
      resolver.hasFragment) {
    throw const FormatException('diagnostic.dohHttpsRequired');
  }
  final labels = host.toLowerCase().replaceFirst(RegExp(r'\.$'), '').split('.');
  if (host.length > 253 ||
      labels.any(
        (label) =>
            !RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$').hasMatch(label),
      ) ||
      InternetAddress.tryParse(host) != null) {
    throw const FormatException('diagnostic.srvHostnameRequired');
  }
  final service = switch (transport) {
    StunTransport.udp => '_stun._udp.',
    StunTransport.tcp => '_stun._tcp.',
    StunTransport.tls => '_stuns._tcp.',
    StunTransport.dtls => '_stuns._udp.',
  };
  final owner = '$service${labels.join('.')}';
  final query = <int>[
    0, 0, // A DoH client can use zero as the DNS message ID.
    1, 0, // Recursion desired.
    0, 1, 0, 0, 0, 0, 0, 0,
    for (final label in owner.split('.')) ...[
      label.length,
      ...ascii.encode(label),
    ],
    0, 0, 33, 0, 1, // Root label, SRV, IN.
  ];
  final http = HttpClient()..connectionTimeout = timeout;
  try {
    return await (() async {
      final request = await http.postUrl(resolver);
      request.followRedirects = false;
      request.headers.contentType = ContentType('application', 'dns-message');
      request.headers.set(HttpHeaders.acceptHeader, 'application/dns-message');
      request.add(query);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok ||
          response.headers.contentType?.mimeType != 'application/dns-message') {
        throw HttpException(
          diagnosticToken('invalidDohResponse', [
            response.statusCode.toString(),
          ]),
        );
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > 65535) {
          throw const FormatException('diagnostic.dnsResponseTooLarge');
        }
        bytes.add(chunk);
      }
      return _parseSrv(bytes.takeBytes(), owner);
    })().timeout(timeout);
  } finally {
    http.close(force: true);
  }
}

List<StunSrvRecord> _parseSrv(Uint8List bytes, String owner) {
  if (bytes.length < 12) {
    throw const FormatException('diagnostic.dnsHeaderTruncated');
  }
  final data = ByteData.sublistView(bytes);
  final flags = data.getUint16(2);
  final answerCount = data.getUint16(6);
  if (data.getUint16(0) != 0 ||
      flags & 0xfa00 != 0x8000 ||
      data.getUint16(4) != 1) {
    throw const FormatException('diagnostic.invalidDnsResponse');
  }
  final question = _name(bytes, 12);
  if (question.end + 4 > bytes.length ||
      question.value != owner ||
      data.getUint16(question.end) != 33 ||
      data.getUint16(question.end + 2) != 1) {
    throw const FormatException('diagnostic.dnsQuestionMismatch');
  }
  final status = flags & 0xf;
  if (status == 3) return const []; // NXDOMAIN
  if (status != 0) {
    throw FormatException(
      diagnosticToken('dnsStatusError', [status.toString()]),
    );
  }

  final result = <StunSrvRecord>[];
  var cursor = question.end + 4;
  for (var i = 0; i < answerCount; i++) {
    final name = _name(bytes, cursor);
    final header = name.end;
    if (header + 10 > bytes.length) {
      throw const FormatException('diagnostic.dnsRecordHeaderTruncated');
    }
    final type = data.getUint16(header);
    final recordClass = data.getUint16(header + 2);
    final size = data.getUint16(header + 8);
    final start = header + 10;
    cursor = start + size;
    if (cursor > bytes.length) {
      throw const FormatException('diagnostic.dnsRecordTruncated');
    }
    if (type != 33 || recordClass != 1 || name.value != owner) continue;
    if (size < 7) throw const FormatException('diagnostic.srvRecordTruncated');
    final target = _name(bytes, start + 6);
    if (target.end != cursor) {
      throw const FormatException('diagnostic.invalidSrvTargetLength');
    }
    if (target.value.isEmpty) {
      throw const FormatException('diagnostic.srvServiceUnavailable');
    }
    final port = data.getUint16(start + 4);
    if (port > 0) {
      result.add(
        StunSrvRecord(
          target.value,
          port,
          data.getUint16(start),
          data.getUint16(start + 2),
        ),
      );
    }
  }
  return result..sort((a, b) => a.priority.compareTo(b.priority));
}

({String value, int end}) _name(Uint8List bytes, int start) {
  final labels = <String>[];
  final visited = <int>{};
  var cursor = start;
  int? end;
  var length = 0;
  while (cursor < bytes.length && visited.add(cursor)) {
    final size = bytes[cursor++];
    if (size == 0) {
      return (value: labels.join('.').toLowerCase(), end: end ?? cursor);
    }
    if (size & 0xc0 == 0xc0) {
      if (cursor >= bytes.length) break;
      final target = ((size & 0x3f) << 8) | bytes[cursor++];
      if (target >= cursor - 2) break;
      end ??= cursor;
      cursor = target;
      continue;
    }
    length += size + 1;
    if (size > 63 || cursor + size > bytes.length || length > 254) break;
    final label = ascii.decode(
      bytes.sublist(cursor, cursor + size),
      allowInvalid: true,
    );
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(label)) break;
    labels.add(label);
    cursor += size;
  }
  throw const FormatException('diagnostic.invalidDnsNameEncoding');
}
