import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:xml/xml.dart';

import 'gateway_mapping.dart';

const _igd = 'urn:schemas-upnp-org:device:InternetGatewayDevice:1';
const _soap = 'http://schemas.xmlsoap.org/soap/envelope/';
const _maxResponseBytes = 128 * 1024;

class UpnpGateway {
  UpnpGateway._(this._gateway, this._source, this._endpoint, this._service);

  final InternetAddress _gateway;
  final InternetAddress _source;
  final Uri _endpoint;
  final String _service;

  static Future<UpnpGateway> discover({
    required InternetAddress gateway,
    required InternetAddress source,
  }) async {
    if ((!isPrivateIpv4(gateway) && !isSharedIpv4(gateway)) ||
        source.type != InternetAddressType.IPv4) {
      throw const FormatException('diagnostic.upnpIpv4Required');
    }
    final socket = await RawDatagramSocket.bind(source, 0);
    socket.multicastHops = 1;
    final search = ascii.encode(
      [
        'M-SEARCH * HTTP/1.1',
        'HOST: 239.255.255.250:1900',
        'MAN: "ssdp:discover"',
        'MX: 2',
        'ST: $_igd',
        '',
        '',
      ].join('\r\n'),
    );
    final location = Completer<Uri>();
    final subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? packet;
      while ((packet = socket.receive()) != null) {
        final received = packet!;
        if (received.address != gateway || location.isCompleted) continue;
        final response = ascii.decode(received.data, allowInvalid: true);
        if (!response.startsWith('HTTP/1.1 200 ')) continue;
        final header = RegExp(
          r'^location:[ \t]*(\S+)[ \t]*\r?$',
          caseSensitive: false,
          multiLine: true,
        ).firstMatch(response);
        final value = header == null ? null : Uri.tryParse(header[1]!);
        if (value != null && _isGatewayUri(value, gateway)) {
          location.complete(value);
        }
      }
    }, onError: location.completeError);
    final Uri descriptor;
    try {
      if (socket.send(search, InternetAddress('239.255.255.250'), 1900) !=
          search.length) {
        throw const SocketException('diagnostic.upnpSsdpIncomplete');
      }
      descriptor = await location.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () =>
            throw const SocketException('diagnostic.upnpNoIgdResponse'),
      );
    } finally {
      socket.close();
      await subscription.cancel();
    }

    final (_, description) = await _http(gateway, source, descriptor);
    final document = XmlDocument.parse(description);
    for (final service in document.descendantElements.where(
      (element) => element.name.local == 'service',
    )) {
      final type = _child(service, 'serviceType');
      final path = _child(service, 'controlURL');
      if (type == null ||
          path == null ||
          !RegExp(
            r'^urn:schemas-upnp-org:service:WAN(?:IP|PPP)Connection:[12]$',
          ).hasMatch(type)) {
        continue;
      }
      final endpoint = descriptor.resolve(path);
      if (_isGatewayUri(endpoint, gateway)) {
        return UpnpGateway._(gateway, source, endpoint, type);
      }
    }
    throw const FormatException('diagnostic.upnpConnectionServiceMissing');
  }

  Future<InternetAddress> externalAddress() async {
    final result = await _action('GetExternalIPAddress', const {});
    final address = InternetAddress.tryParse(
      _descendant(result, 'NewExternalIPAddress') ?? '',
    );
    if (address == null) {
      throw const FormatException('diagnostic.upnpWanInvalid');
    }
    return address;
  }

  Future<GatewayLease> createLease({
    required int localPort,
    required MappedTransport transport,
    required Duration duration,
  }) async {
    RangeError.checkValueInInterval(localPort, 1, 65535, 'localPort');
    RangeError.checkValueInInterval(duration.inSeconds, 1, 120, 'duration');
    final external = await externalAddress();
    final arguments = {
      'NewRemoteHost': '',
      'NewExternalPort': '$localPort',
      'NewProtocol': transport.name.toUpperCase(),
    };
    if (await _entry(arguments) != null) {
      throw const SocketException('diagnostic.upnpPortAlreadyMapped');
    }
    final owner =
        'PureNATCheck-${Random.secure().nextInt(1 << 32).toRadixString(16)}';
    Future<void> remove() async {
      final entry = await _entry(arguments);
      if (entry == null) return;
      if (_descendant(entry, 'NewPortMappingDescription') != owner ||
          _descendant(entry, 'NewInternalClient') != _source.address ||
          _descendant(entry, 'NewInternalPort') != '$localPort') {
        throw const SocketException('diagnostic.upnpLeaseUnconfirmed');
      }
      await _action('DeletePortMapping', arguments);
    }

    try {
      await _action('AddPortMapping', {
        ...arguments,
        'NewInternalPort': '$localPort',
        'NewInternalClient': _source.address,
        'NewEnabled': '1',
        'NewPortMappingDescription': owner,
        'NewLeaseDuration': '${duration.inSeconds}',
      });
      final entry = await _entry(arguments);
      final seconds = entry == null
          ? null
          : int.tryParse(_descendant(entry, 'NewLeaseDuration') ?? '');
      if (seconds == null || seconds <= 0) {
        throw const FormatException('diagnostic.upnpTemporaryLeaseUnverified');
      }
      return GatewayLease(
        externalAddress: external,
        externalPort: localPort,
        internalPort: localPort,
        duration: Duration(seconds: seconds),
        remove: remove,
      );
    } catch (_) {
      await remove();
      rethrow;
    }
  }

  Future<XmlDocument?> _entry(Map<String, String> arguments) async {
    try {
      return await _action('GetSpecificPortMappingEntry', arguments);
    } on _UpnpFault catch (failure) {
      if (failure.code == 714) return null;
      rethrow;
    }
  }

  Future<XmlDocument> _action(
    String name,
    Map<String, String> arguments,
  ) async {
    final builder = XmlBuilder();
    builder.element(
      's:Envelope',
      namespaceUris: {'s': _soap},
      nest: () {
        builder.element(
          's:Body',
          nest: () {
            builder.element(
              'u:$name',
              namespaceUris: {'u': _service},
              nest: () {
                for (final entry in arguments.entries) {
                  builder.element(entry.key, nest: entry.value);
                }
              },
            );
          },
        );
      },
    );
    final (status, body) = await _http(
      _gateway,
      _source,
      _endpoint,
      action: '"$_service#$name"',
      payload: builder.buildDocument().toXmlString(),
    );
    final response = XmlDocument.parse(body);
    final errorCode = int.tryParse(_descendant(response, 'errorCode') ?? '');
    if (errorCode != null) throw _UpnpFault(errorCode);
    if (status < 200 ||
        status >= 300 ||
        !response.descendantElements.any(
          (element) => element.name.local == '${name}Response',
        )) {
      throw HttpException(
        diagnosticToken('upnpActionInvalid', [name, status.toString()]),
        uri: _endpoint,
      );
    }
    return response;
  }
}

class _UpnpFault implements Exception {
  const _UpnpFault(this.code);
  final int code;
  @override
  String toString() => diagnosticToken('upnpSoapError', [code.toString()]);
}

String? _child(XmlElement parent, String name) => parent.childElements
    .where((element) => element.name.local == name)
    .firstOrNull
    ?.innerText
    .trim();

String? _descendant(XmlDocument document, String name) => document
    .descendantElements
    .where((element) => element.name.local == name)
    .firstOrNull
    ?.innerText
    .trim();

bool _isGatewayUri(Uri uri, InternetAddress gateway) =>
    uri.scheme == 'http' &&
    InternetAddress.tryParse(uri.host) == gateway &&
    uri.userInfo.isEmpty &&
    !uri.hasFragment;

Future<(int, String)> _http(
  InternetAddress gateway,
  InternetAddress source,
  Uri uri, {
  String? action,
  String? payload,
}) async {
  if (!_isGatewayUri(uri, gateway)) {
    throw const FormatException('diagnostic.upnpControlAddressMismatch');
  }
  final client = HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 3)
    ..connectionFactory = (uri, proxyHost, proxyPort) =>
        Socket.startConnect(gateway, uri.port, sourceAddress: source);
  const timeout = Duration(seconds: 5);
  try {
    final request = await client
        .openUrl(action == null ? 'GET' : 'POST', uri)
        .timeout(timeout);
    request.followRedirects = false;
    if (action != null) {
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'text/xml; charset=utf-8',
      );
      request.headers.set('SOAPACTION', action);
      request.add(utf8.encode(payload!));
    }
    final response = await request.close().timeout(timeout);
    if (action == null && response.statusCode != 200) {
      throw HttpException(
        diagnosticToken('upnpDescriptionFetchFailed', [
          response.statusCode.toString(),
        ]),
        uri: uri,
      );
    }
    final bytes = await response
        .fold<List<int>>([], (buffer, chunk) {
          if (buffer.length + chunk.length > _maxResponseBytes) {
            throw const FormatException('diagnostic.upnpResponseTooLarge');
          }
          return buffer..addAll(chunk);
        })
        .timeout(timeout);
    final body = utf8.decode(bytes);
    if (body.toUpperCase().contains('<!DOCTYPE')) {
      throw const FormatException('diagnostic.upnpUnsupportedXmlDoctype');
    }
    return (response.statusCode, body);
  } finally {
    client.close(force: true);
  }
}
