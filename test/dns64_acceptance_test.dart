import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nat_tester/advanced/network_evidence.dart';

void main() {
  Future<Object> detect(List<String> addresses) => discoverDns64(
    lookup: (name, type) async {
      expect(name, 'ipv4only.arpa.');
      expect(type, InternetAddressType.IPv6);
      return addresses.map(InternetAddress.new).toList();
    },
  );

  test('IPv4-mapped resolver answers are not DNS64 synthesis', () async {
    final result = await detect(['::ffff:192.0.0.170', '::ffff:192.0.0.171']);
    expect(result, containsPair('synthesizedPrefixes', isEmpty));
    expect(result, containsPair('AAAA', isEmpty));
  });

  test('paired NAT64 addresses still identify the DNS64 prefix', () async {
    final result = await detect([
      '::ffff:192.0.0.170',
      '64:ff9b::c000:aa',
      '64:ff9b::c000:ab',
    ]);
    expect(result, containsPair('synthesizedPrefixes', ['64:ff9b::/96']));
  });
}
