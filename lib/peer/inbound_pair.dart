import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'controlled_probe.dart';

const _inviteLifetime = Duration(minutes: 2);
const _ioTimeout = Duration(seconds: 4);
const _magic = 'PNAT1';
const _tokenLength = 32;
const _wireLength = _magic.length + '_q:'.length + _tokenLength * 2 + 1;
final _random = Random.secure();
final _tokenPattern = RegExp(r'^[A-Za-z0-9_-]{32}$');

String _ticket() =>
    base64UrlEncode(List<int>.generate(24, (_) => _random.nextInt(256)));

class InboundInvite {
  const InboundInvite._({
    required this.transport,
    required this.address,
    required this.port,
    required this.expiresAt,
    required String ticket,
  }) : _ticket = ticket;

  factory InboundInvite.parse(String value) {
    value = value.trim();
    if (!value.startsWith('nat-inbound:') || value.length > 512) {
      throw const FormatException('diagnostic.inboundInviteRequired');
    }
    final encoded = value.substring('nat-inbound:'.length);
    final json = jsonDecode(utf8.decode(base64Url.decode(encoded)));
    if (json is! Map<String, dynamic> || json['v'] != 1) {
      throw const FormatException('diagnostic.invalidInviteVersion');
    }
    final addressValue = json['address'];
    if (addressValue is! String) {
      throw const FormatException('diagnostic.invalidInviteTarget');
    }
    final address = parseAdvertisedAddress(addressValue);
    final port = json['port'];
    final expiration = json['expiration'];
    final ticket = json['ticket'];
    final transport = switch (json['transport']) {
      'udp' => ProbeTransport.udp,
      'tcp' => ProbeTransport.tcp,
      _ => null,
    };
    if (port is! int ||
        port < 1 ||
        port > 65535 ||
        expiration is! int ||
        ticket is! String ||
        !_tokenPattern.hasMatch(ticket) ||
        transport == null) {
      throw const FormatException('diagnostic.invalidInviteDetails');
    }
    final now = DateTime.now();
    final timestamp = now.millisecondsSinceEpoch;
    if (expiration <= timestamp ||
        expiration > timestamp + _inviteLifetime.inMilliseconds) {
      throw const FormatException('diagnostic.inviteExpiredOrClockMismatch');
    }
    return InboundInvite._(
      transport: transport,
      address: address,
      port: port,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(expiration),
      ticket: ticket,
    );
  }

  static InternetAddress parseAdvertisedAddress(String input) {
    final address = InternetAddress.tryParse(input.trim());
    if (address == null ||
        address.isMulticast ||
        address.isLinkLocal ||
        address == InternetAddress.anyIPv4 ||
        address == InternetAddress.anyIPv6 ||
        address.address == '255.255.255.255') {
      throw const FormatException('diagnostic.unicastPeerAddressRequired');
    }
    return address;
  }

  final ProbeTransport transport;
  final InternetAddress address;
  final int port;
  final DateTime expiresAt;
  final String _ticket;

  String encode() =>
      'nat-inbound:${base64UrlEncode(utf8.encode(jsonEncode({'v': 1, 'transport': transport.name, 'address': address.address, 'port': port, 'ticket': _ticket, 'expiration': expiresAt.millisecondsSinceEpoch})))}';

  String get endpoint => _endpoint(address, port);
}

class InboundObservation {
  const InboundObservation({
    required this.remoteAddress,
    required this.remotePort,
    required this.at,
    this.elapsed,
  });

  final InternetAddress remoteAddress;
  final int remotePort;
  final DateTime at;
  final Duration? elapsed;

  String get endpoint => _endpoint(remoteAddress, remotePort);
}

String _endpoint(InternetAddress address, int port) =>
    address.type == InternetAddressType.IPv6
    ? '[${address.address}]:$port'
    : '${address.address}:$port';

Uint8List _wire(String kind, String ticket, String nonce) =>
    Uint8List.fromList(ascii.encode('${_magic}_$kind:$ticket:$nonce'));

String? _requestNonce(List<int> input, String ticket) {
  if (input.length != _wireLength) return null;
  final message = ascii.decode(input, allowInvalid: true);
  final fields = message.split(':');
  if (fields.length != 3 ||
      fields[0] != '${_magic}_q' ||
      fields[1] != ticket ||
      !_tokenPattern.hasMatch(fields[2])) {
    return null;
  }
  return fields[2];
}

bool _matches(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<List<int>?> _readMessage(Socket socket) async {
  final received = BytesBuilder(copy: false);
  try {
    await for (final chunk in socket.timeout(_ioTimeout)) {
      if (received.length + chunk.length > _wireLength) return null;
      received.add(chunk);
      if (received.length == _wireLength) return received.takeBytes();
    }
  } on SocketException {
    return null;
  } on TimeoutException {
    return null;
  }
  return null;
}

class InboundListener {
  InboundListener._(this.invite, this.localAddress, this.localPort);

  static Future<InboundListener> open({
    required ProbeTransport transport,
    required InternetAddress advertisedAddress,
    int? advertisedPort,
    InternetAddress? bindAddress,
    int bindPort = 0,
  }) async {
    InboundInvite.parseAdvertisedAddress(advertisedAddress.address);
    if (bindPort < 0 ||
        bindPort > 65535 ||
        (advertisedPort != null &&
            (advertisedPort < 1 || advertisedPort > 65535))) {
      throw const FormatException('diagnostic.invalidInboundPorts');
    }
    final local =
        bindAddress ??
        (advertisedAddress.type == InternetAddressType.IPv6
            ? InternetAddress.anyIPv6
            : InternetAddress.anyIPv4);
    final udp = transport == ProbeTransport.udp
        ? await RawDatagramSocket.bind(local, bindPort)
        : null;
    final tcp = transport == ProbeTransport.tcp
        ? await ServerSocket.bind(local, bindPort)
        : null;
    final port = udp?.port ?? tcp!.port;
    final listener = InboundListener._(
      InboundInvite._(
        transport: transport,
        address: advertisedAddress,
        port: advertisedPort ?? port,
        expiresAt: DateTime.now().add(_inviteLifetime),
        ticket: _ticket(),
      ),
      local,
      port,
    );
    listener._udp = udp;
    listener._tcp = tcp;
    listener._start();
    return listener;
  }

  final InboundInvite invite;
  final InternetAddress localAddress;
  final int localPort;
  final _observation = Completer<InboundObservation?>();
  final _connections = <Socket>{};
  RawDatagramSocket? _udp;
  ServerSocket? _tcp;
  Timer? _expires;
  bool _closed = false;
  bool _accepted = false;

  Future<InboundObservation?> get observation => _observation.future;
  String get localEndpoint => _endpoint(localAddress, localPort);

  void _start() {
    _expires = Timer(_inviteLifetime, () => unawaited(close()));
    final udp = _udp;
    udp?.listen((event) {
      if (event != RawSocketEvent.read || _accepted || _closed) return;
      Datagram? packet;
      while ((packet = udp.receive()) != null) {
        final datagram = packet!;
        final nonce = _requestNonce(datagram.data, invite._ticket);
        if (nonce == null) continue;
        final response = _wire('a', invite._ticket, nonce);
        try {
          if (udp.send(response, datagram.address, datagram.port) ==
              response.length) {
            _accept(datagram.address, datagram.port);
          }
        } on SocketException {
          // Wait for a legitimate arrival while the invitation remains valid.
        }
        return;
      }
    }, onError: _fail);
    _tcp?.listen((socket) {
      if (_accepted || _closed || _connections.length >= 8) {
        socket.destroy();
        return;
      }
      _connections.add(socket);
      unawaited(_handleTcp(socket));
    }, onError: _fail);
  }

  void _fail(Object error, StackTrace stack) {
    if (!_observation.isCompleted) {
      _observation.completeError(error, stack);
      unawaited(close());
    }
  }

  void _accept(InternetAddress source, int port) {
    _accepted = true;
    _observation.complete(
      InboundObservation(
        remoteAddress: source,
        remotePort: port,
        at: DateTime.now(),
      ),
    );
    unawaited(close());
  }

  Future<void> _handleTcp(Socket socket) async {
    try {
      final frame = await _readMessage(socket).timeout(_ioTimeout);
      if (frame == null || _accepted || _closed) return;
      final nonce = _requestNonce(frame, invite._ticket);
      if (nonce == null) return;
      // Reserve the invite before flushing the acknowledgement.
      _accepted = true;
      final remoteAddress = socket.remoteAddress;
      final remotePort = socket.remotePort;
      socket.add(_wire('a', invite._ticket, nonce));
      await socket.flush().timeout(_ioTimeout);
      if (!_closed) _accept(remoteAddress, remotePort);
    } on TimeoutException {
      if (!_closed && !_observation.isCompleted) _accepted = false;
    } on SocketException {
      if (!_closed && !_observation.isCompleted) _accepted = false;
    } finally {
      _connections.remove(socket);
      socket.destroy();
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _expires?.cancel();
    if (!_observation.isCompleted) _observation.complete(null);
    _udp?.close();
    for (final socket in _connections) {
      socket.destroy();
    }
    _connections.clear();
    await _tcp?.close();
  }
}

Future<InboundObservation?> verifyInboundInvite(
  InboundInvite invite, {
  void Function(void Function())? onCancel,
}) async {
  if (!DateTime.now().isBefore(invite.expiresAt)) {
    throw const FormatException('diagnostic.inviteExpired');
  }
  final nonce = _ticket();
  final request = _wire('q', invite._ticket, nonce);
  final response = _wire('a', invite._ticket, nonce);
  final clock = Stopwatch()..start();
  final confirmed = switch (invite.transport) {
    ProbeTransport.tcp => await _verifyTcp(invite, request, response, onCancel),
    ProbeTransport.udp => await _verifyUdp(invite, request, response, onCancel),
  };
  return confirmed
      ? InboundObservation(
          remoteAddress: invite.address,
          remotePort: invite.port,
          at: DateTime.now(),
          elapsed: clock.elapsed,
        )
      : null;
}

Future<bool> _verifyTcp(
  InboundInvite invite,
  Uint8List request,
  Uint8List response,
  void Function(void Function())? onCancel,
) async {
  final socket = await Socket.connect(
    invite.address,
    invite.port,
    timeout: _ioTimeout,
  );
  try {
    var cancelled = false;
    onCancel?.call(() {
      cancelled = true;
      socket.destroy();
    });
    if (cancelled) return false;
    socket.add(request);
    await socket.flush().timeout(_ioTimeout);
    final inbound = await _readMessage(socket).timeout(_ioTimeout);
    return inbound != null && _matches(inbound, response);
  } finally {
    socket.destroy();
  }
}

Future<bool> _verifyUdp(
  InboundInvite invite,
  Uint8List request,
  Uint8List response,
  void Function(void Function())? onCancel,
) async {
  final socket = await RawDatagramSocket.bind(
    invite.address.type == InternetAddressType.IPv6
        ? InternetAddress.anyIPv6
        : InternetAddress.anyIPv4,
    0,
  );
  final result = Completer<bool>();
  final subscription = socket.listen((event) {
    if (event != RawSocketEvent.read || result.isCompleted) return;
    Datagram? packet;
    while ((packet = socket.receive()) != null) {
      if (packet!.address == invite.address &&
          packet.port == invite.port &&
          _matches(packet.data, response)) {
        result.complete(true);
        return;
      }
    }
  });
  try {
    onCancel?.call(() {
      if (!result.isCompleted) result.complete(false);
      socket.close();
    });
    if (result.isCompleted) return false;
    if (socket.send(request, invite.address, invite.port) != request.length) {
      throw const SocketException('diagnostic.inboundUdpNotSent');
    }
    return await result.future.timeout(_ioTimeout, onTimeout: () => false);
  } finally {
    socket.close();
    await subscription.cancel();
  }
}
