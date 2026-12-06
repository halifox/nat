import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import '../protocol/stun_message.dart';
import 'nat_models.dart';
import 'stun_packet.dart';
import '../protocol/stun_datagram.dart';

enum NatProbeScope { full, bindingLifetime, hairpin }

class NatDetector {
  NatDetector.fromUri(
    this.serverUri, {
    this.localIp,
    this.addressType,
    this.localPort = 0,
    this.initialRto = const Duration(milliseconds: 200),
    this.maxRetransmissions = 2,
    this.responseTimeoutMultiplier = 2,
    this.requestTimeout = const Duration(seconds: 1),
    this.initialBindingLifetimeProbe = const Duration(milliseconds: 300),
    this.maxBindingLifetimeProbe = const Duration(seconds: 1),
    this.bindingLifetimePrecision = const Duration(milliseconds: 200),
    this.fragmentPaddingBytes = 1024,
    this.includeFingerprint = true,
    this.software,
    this.onLog,
  });

  final String serverUri;
  final String? localIp;
  final InternetAddressType? addressType;
  final int localPort;
  final Duration initialRto;
  final int maxRetransmissions;
  final int responseTimeoutMultiplier;
  final Duration requestTimeout;
  final Duration initialBindingLifetimeProbe;
  final Duration maxBindingLifetimeProbe;
  final Duration bindingLifetimePrecision;
  final int fragmentPaddingBytes;
  final bool includeFingerprint;
  final String? software;
  final void Function(String message)? onLog;

  Uint8List? _validate() {
    RangeError.checkValueInInterval(localPort, 0, 65535, 'localPort');
    RangeError.checkNotNegative(maxRetransmissions, 'maxRetransmissions');
    RangeError.checkValueInInterval(
      fragmentPaddingBytes,
      0,
      65472,
      'fragmentPaddingBytes',
    );
    if (initialRto <= Duration.zero ||
        requestTimeout <= Duration.zero ||
        responseTimeoutMultiplier < 1 ||
        initialBindingLifetimeProbe <= Duration.zero ||
        bindingLifetimePrecision <= Duration.zero ||
        maxBindingLifetimeProbe < initialBindingLifetimeProbe) {
      throw const FormatException('探测超时、倍数和存活时间范围无效。');
    }
    final name = software;
    if (name == null || name.isEmpty) return null;
    final bytes = utf8.encode(name);
    if (name.runes.length > 127 || bytes.length >= 763) {
      throw const FormatException('STUN SOFTWARE 最多包含 127 个字符。');
    }
    return Uint8List.fromList(bytes);
  }

  Future<NatBehaviorReport> detect({
    NatProbeScope scope = NatProbeScope.full,
  }) async {
    final softwareBytes = _validate();
    final input = serverUri.trim().replaceFirst(
      RegExp(r'^stun:(?://)?', caseSensitive: false),
      '',
    );
    final uri = Uri.parse('udp://$input');
    if (uri.host.isEmpty ||
        uri.path.isNotEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        input.endsWith(':')) {
      throw const FormatException('请输入 UDP STUN 地址，例如 stun:host:3478。');
    }
    final port = uri.hasPort ? uri.port : 3478;
    RangeError.checkValueInInterval(port, 1, 65535, 'serverPort');

    final bindIp = localIp;
    final explicit = bindIp == null
        ? null
        : InternetAddress.tryParse(bindIp.trim());
    if (bindIp != null && explicit == null) {
      throw const FormatException('本地绑定 IP 必须是有效的 IPv4 或 IPv6 地址。');
    }
    if (explicit != null &&
        addressType != null &&
        explicit.type != addressType) {
      throw const FormatException('本地绑定 IP 与所选地址族不一致。');
    }
    final family = explicit?.type ?? addressType ?? InternetAddressType.any;
    final addresses = await InternetAddress.lookup(
      uri.host,
      type: family,
    ).timeout(const Duration(seconds: 5));
    NatBehaviorReport? failure;
    SocketException? socketError;
    for (final address in addresses) {
      final target = (address: address, port: port);
      final bindAddress =
          explicit ??
          (address.type == InternetAddressType.IPv6
              ? InternetAddress.anyIPv6
              : InternetAddress.anyIPv4);
      final probe = _NatProbe(this, bindAddress, softwareBytes);
      try {
        final report = await probe.run(target, scope);
        if (report.reachability == NatReachability.reachable) return report;
        if (failure == null ||
            report.reachability == NatReachability.undetermined) {
          failure = report;
        }
      } on SocketException catch (error) {
        socketError = error;
        onLog?.call('${endpointText(target)}：$error');
      }
    }
    if (failure != null) return failure;
    throw socketError ?? const SocketException('没有可用的 STUN 服务地址。');
  }
}

class _NatProbe {
  _NatProbe(this.settings, this.bindAddress, this.software);

  final NatDetector settings;
  final InternetAddress bindAddress;
  final Uint8List? software;
  final warnings = <String>[];
  final _transactionClock = Stopwatch()..start();
  final _recentStarts = <int>[];

  void log(String message) => settings.onLog?.call(message);

  Future<StunUdpChannel> _bind([int port = 0]) async {
    return StunUdpChannel(await RawDatagramSocket.bind(bindAddress, port));
  }

  StunTransactionRequest _packet(Map<int, Uint8List> attributes) {
    final name = software;
    return StunTransactionRequest({
      ...attributes,
      stunSoftwareType: ?name,
    }, fingerprint: settings.includeFingerprint);
  }

  Future<({StunDatagramReply reply, bool redirected})?> _exchange(
    StunUdpChannel sender,
    StunEndpoint target, {
    Map<int, Uint8List> attributes = const {},
    StunEndpoint? alternateSource,
    StunUdpChannel? receiver,
    bool reserveNext = false,
  }) async {
    // RFC 5780 section 5 recommends at most ten new transactions per second.
    // Reserve a slot for RESPONSE-PORT so pacing cannot extend the idle sample.
    final limit = reserveNext ? 9 : 10;
    final now = _transactionClock.elapsedMicroseconds;
    _recentStarts.removeWhere((start) => now - start >= 1000000);
    while (_recentStarts.length >= limit) {
      final wait =
          1000000 -
          (_transactionClock.elapsedMicroseconds - _recentStarts.removeAt(0));
      if (wait > 0) {
        await Future<void>.delayed(Duration(microseconds: wait));
      }
    }
    _recentStarts.add(_transactionClock.elapsedMicroseconds);
    final request = _packet(attributes);
    final completion =
        Completer<({StunDatagramReply reply, bool redirected})>();
    void receive(Datagram datagram, bool redirected) {
      final source = (address: datagram.address, port: datagram.port);
      if (completion.isCompleted ||
          (source != target && source != alternateSource) ||
          !request.matches(datagram.data)) {
        return;
      }
      final reply = StunDatagramReply.decode(datagram);
      if (reply == null ||
          (reply.type != 0x0101 && reply.type != 0x0111) ||
          (reply.success && reply.mapped == null)) {
        return;
      }
      completion.complete((reply: reply, redirected: redirected));
    }

    void fail(Object error, StackTrace stack) {
      if (!completion.isCompleted) completion.completeError(error, stack);
    }

    sender.receive = (datagram) => receive(datagram, false);
    sender.fail = fail;
    receiver?.receive = (datagram) => receive(datagram, true);
    receiver?.fail = fail;

    final clock = Stopwatch()..start();
    var rto = settings.initialRto.inMicroseconds;
    final budget = settings.requestTimeout.inMicroseconds;
    try {
      for (var attempt = 0; attempt <= settings.maxRetransmissions; attempt++) {
        final remaining = budget - clock.elapsedMicroseconds;
        if (attempt > 0 && remaining <= 0) break;
        final wait = attempt == settings.maxRetransmissions
            ? settings.initialRto.inMicroseconds *
                  settings.responseTimeoutMultiplier
            : rto;
        log('Binding → ${endpointText(target)} (#${attempt + 1})');
        sender.send(request.bytes, target);
        final result = await completion.future
            .then<({StunDatagramReply reply, bool redirected})?>(
              (reply) => reply,
            )
            .timeout(
              Duration(microseconds: max(1, min(wait, remaining))),
              onTimeout: () => null,
            );
        if (result != null) {
          final reply = result.reply;
          log(
            'Binding ← ${endpointText(reply.source)} '
            '${reply.success ? endpointText(reply.mapped!) : 'error ${reply.errorCode ?? "?"}'}',
          );
          return result;
        }
        rto = min(rto * 2, budget);
      }
      log('Binding 超时：${endpointText(target)}');
      return null;
    } finally {
      sender.receive = null;
      sender.fail = null;
      receiver?.receive = null;
      receiver?.fail = null;
    }
  }

  Future<T> _optional<T>(
    String name,
    Future<T> Function() probe,
    T unavailable,
  ) async {
    try {
      return await probe();
    } on SocketException catch (error) {
      warnings.add('$name 探测失败：$error');
      return unavailable;
    }
  }

  Future<NatBehaviorReport> run(
    StunEndpoint target,
    NatProbeScope scope,
  ) async {
    final primary = await _bind(settings.localPort);
    final boundEndpoint = (address: bindAddress, port: primary.port);
    try {
      final baseline = (await _exchange(primary, target))?.reply;
      final mapped = baseline?.mapped;
      if (baseline == null || !baseline.success || mapped == null) {
        return NatBehaviorReport(
          reachability: NatReachability.undetermined,
          serverEndpoint: endpointText(target),
          localAddress: endpointText(boundEndpoint),
          legacyNatType: NatLegacyType.unknown,
          warnings: [
            if (baseline == null)
              '该目标未返回 STUN 响应，无法单凭本次超时判定 UDP 被阻断。'
            else
              'STUN Binding 失败，错误码 ${baseline.errorCode ?? "未知"}。',
          ],
        );
      }

      final alternate = baseline.address(stunOtherAddressType);
      final origin = baseline.address(stunResponseOriginType);
      final usableAlternate =
          alternate != null &&
          alternate.address.type == target.address.type &&
          alternate.address != target.address &&
          alternate.port != target.port &&
          alternate.port != 0;
      final full = scope == NatProbeScope.full;
      if (full && !usableAlternate) {
        warnings.add('服务端未提供可用的 OTHER-ADDRESS，无法完整探测映射和过滤行为。');
      }
      if (origin != null && origin != baseline.source) {
        warnings.add('RESPONSE-ORIGIN 与 UDP 报文源端点不一致。');
      }

      final local = await _localEndpoint(target, mapped, boundEndpoint);
      final filtering = !full
          ? (NatFilteringBehavior.undetermined, NatCapabilitySupport.unknown)
          : usableAlternate
          ? await _optional(
              '过滤行为',
              () async {
                if (settings.localPort != 0) {
                  return _filtering(primary, target, alternate);
                }
                final filterSocket = await _bind();
                try {
                  return await _filtering(filterSocket, target, alternate);
                } finally {
                  await filterSocket.close();
                }
              },
              (NatFilteringBehavior.undetermined, NatCapabilitySupport.unknown),
            )
          : (
              NatFilteringBehavior.unsupported,
              NatCapabilitySupport.unsupported,
            );
      final mapping = !full
          ? NatMappingBehavior.undetermined
          : usableAlternate
          ? await _optional(
              '映射行为',
              () => _mapping(primary, target, alternate, mapped),
              NatMappingBehavior.undetermined,
            )
          : NatMappingBehavior.unsupported;

      final secondary = await _optional('辅助 UDP 端口', () => _bind(), null);
      try {
        final lifetime = scope == NatProbeScope.hairpin || secondary == null
            ? (null, NatCapabilitySupport.unknown)
            : await _optional(
                '映射存活时间',
                () => _bindingLifetime(
                  primary,
                  secondary,
                  target,
                  measure: local.natted != false,
                ),
                (null, NatCapabilitySupport.unknown),
              );
        final hairpin = switch (local.natted) {
          _ when scope == NatProbeScope.bindingLifetime =>
            NatProbeStatus.undetermined,
          true when secondary != null => await _hairpin(
            primary,
            secondary,
            target,
            mapped,
          ),
          false => NatProbeStatus.unsupported,
          _ => NatProbeStatus.undetermined,
        };
        final fragment = full
            ? await _optional('分片', () => _fragment(primary, target), (
                NatProbeStatus.undetermined,
                NatCapabilitySupport.unknown,
              ))
            : (NatProbeStatus.undetermined, NatCapabilitySupport.unknown);
        final plain = baseline.address(stunMappedAddressType);
        final xor = baseline.address(stunXorMappedAddressType);

        log('探测结束，映射 ${mapping.name}，过滤 ${filtering.$1.name}。');
        return NatBehaviorReport(
          reachability: NatReachability.reachable,
          serverEndpoint: endpointText(baseline.source),
          localAddress: endpointText(local.endpoint),
          mappedAddress: endpointText(mapped),
          isNatted: local.natted,
          mappingBehavior: mapping,
          filteringBehavior: filtering.$1,
          bindingLifetimeEstimate: lifetime.$1,
          hairpinning: hairpin,
          fragmentHandling: fragment.$1,
          algDetected: plain == null || xor == null ? null : plain != xor,
          serverCapabilities: NatServerCapabilities(
            otherAddress: alternate == null
                ? NatCapabilitySupport.unsupported
                : NatCapabilitySupport.supported,
            responseOrigin: origin == null
                ? NatCapabilitySupport.unsupported
                : NatCapabilitySupport.supported,
            changeRequest: filtering.$2,
            responsePort: lifetime.$2,
            padding: fragment.$2,
          ),
          legacyNatType: _legacy(local.natted, mapping, filtering.$1),
          warnings: List.unmodifiable(warnings),
        );
      } finally {
        await secondary?.close();
      }
    } finally {
      await primary.close();
    }
  }

  Future<({StunEndpoint endpoint, bool? natted})> _localEndpoint(
    StunEndpoint target,
    StunEndpoint mapped,
    StunEndpoint bound,
  ) async {
    if (target.address.isLoopback &&
        (bindAddress == InternetAddress.anyIPv4 ||
            bindAddress == InternetAddress.anyIPv6)) {
      final endpoint = (address: target.address, port: bound.port);
      return (endpoint: endpoint, natted: endpoint != mapped);
    }
    if (bindAddress != InternetAddress.anyIPv4 &&
        bindAddress != InternetAddress.anyIPv6) {
      return (endpoint: bound, natted: bound != mapped);
    }

    try {
      final interfaces = await NetworkInterface.list(
        type: target.address.type,
        includeLinkLocal: target.address.isLinkLocal,
      );
      final addresses = interfaces
          .expand((interface) => interface.addresses)
          .toSet();
      if (addresses.contains(mapped.address)) {
        return (
          endpoint: (address: mapped.address, port: bound.port),
          natted: bound.port != mapped.port,
        );
      }
      if (addresses.length == 1) {
        return (
          endpoint: (address: addresses.single, port: bound.port),
          natted: true,
        );
      }
      warnings.add('UDP 使用通配地址绑定，无法确定实际出口网卡。');
      return (
        endpoint: bound,
        natted: bound.port != mapped.port || addresses.isNotEmpty ? true : null,
      );
    } on SocketException {
      warnings.add('无法枚举本地接口，使用 UDP 绑定地址。');
      return (endpoint: bound, natted: bound.port != mapped.port ? true : null);
    }
  }

  Future<NatMappingBehavior> _mapping(
    StunUdpChannel channel,
    StunEndpoint primary,
    StunEndpoint alternate,
    StunEndpoint mapped,
  ) async {
    final otherIp = (address: alternate.address, port: primary.port);
    final test2 = (await _exchange(channel, otherIp))?.reply;
    final mapped2 = test2?.mapped;
    if (test2?.success != true || mapped2 == null) {
      return NatMappingBehavior.undetermined;
    }
    if (mapped2 == mapped) return NatMappingBehavior.endpointIndependent;
    final test3 = (await _exchange(channel, alternate))?.reply;
    final mapped3 = test3?.mapped;
    if (test3?.success != true || mapped3 == null) {
      return NatMappingBehavior.undetermined;
    }
    return mapped3 == mapped2
        ? NatMappingBehavior.addressDependent
        : NatMappingBehavior.addressAndPortDependent;
  }

  Future<(NatFilteringBehavior, NatCapabilitySupport)> _filtering(
    StunUdpChannel channel,
    StunEndpoint primary,
    StunEndpoint alternate,
  ) async {
    final changedPort = (address: primary.address, port: alternate.port);
    final both = (await _exchange(
      channel,
      primary,
      attributes: {stunChangeRequestType: stunUnsignedAttribute(0x06)},
      alternateSource: alternate,
    ))?.reply;
    if (both?.source == alternate && both?.success == true) {
      return (
        NatFilteringBehavior.endpointIndependent,
        NatCapabilitySupport.supported,
      );
    }
    if (both?.rejects(stunChangeRequestType) == true || both?.success == true) {
      return (
        NatFilteringBehavior.unsupported,
        NatCapabilitySupport.unsupported,
      );
    }
    final port = (await _exchange(
      channel,
      primary,
      attributes: {stunChangeRequestType: stunUnsignedAttribute(0x02)},
      alternateSource: changedPort,
    ))?.reply;
    final portAllowed = port?.source == changedPort && port?.success == true;
    if (!portAllowed &&
        (port?.rejects(stunChangeRequestType) == true ||
            port?.success == true)) {
      return (
        NatFilteringBehavior.unsupported,
        NatCapabilitySupport.unsupported,
      );
    }
    if (both != null || (port != null && !portAllowed)) {
      return (NatFilteringBehavior.undetermined, NatCapabilitySupport.unknown);
    }
    final control = await _bind();
    try {
      // A separate socket may authorize the two alternate sources without
      // changing the filtering state observed above.
      for (final test in [
        (alternate, 0x06),
        if (!portAllowed) (changedPort, 0x02),
      ]) {
        final direct = (await _exchange(control, test.$1))?.reply;
        if (direct?.success != true) {
          return (
            NatFilteringBehavior.undetermined,
            NatCapabilitySupport.unknown,
          );
        }
        final redirected = (await _exchange(
          control,
          primary,
          attributes: {stunChangeRequestType: stunUnsignedAttribute(test.$2)},
          alternateSource: test.$1,
        ))?.reply;
        if (redirected?.source != test.$1 || redirected?.success != true) {
          return (
            NatFilteringBehavior.undetermined,
            NatCapabilitySupport.unknown,
          );
        }
      }
      final baseline = (await _exchange(channel, primary))?.reply;
      if (baseline?.success != true) {
        return (
          NatFilteringBehavior.undetermined,
          NatCapabilitySupport.supported,
        );
      }
      return (
        portAllowed
            ? NatFilteringBehavior.addressDependent
            : NatFilteringBehavior.addressAndPortDependent,
        NatCapabilitySupport.supported,
      );
    } finally {
      await control.close();
    }
  }

  Future<(Duration?, NatCapabilitySupport)> _bindingLifetime(
    StunUdpChannel primary,
    StunUdpChannel control,
    StunEndpoint target, {
    required bool measure,
  }) async {
    Future<({bool? alive, NatCapabilitySupport support})> sample(
      Duration idle,
    ) async {
      final refreshed = (await _exchange(
        primary,
        target,
        reserveNext: true,
      ))?.reply;
      final mapped = refreshed?.mapped;
      if (refreshed?.success != true || mapped == null) {
        return (alive: null, support: NatCapabilitySupport.unknown);
      }
      if (idle > Duration.zero) await Future<void>.delayed(idle);
      final result = await _exchange(
        control,
        target,
        attributes: {
          stunResponsePortType: stunUnsignedAttribute(mapped.port, port: true),
        },
        receiver: primary,
      );
      if (result?.reply.rejects(stunResponsePortType) == true ||
          (result?.reply.success == true &&
              !result!.redirected &&
              mapped.port != control.port)) {
        return (alive: null, support: NatCapabilitySupport.unsupported);
      }
      if (result != null && !result.reply.success) {
        return (alive: null, support: NatCapabilitySupport.unknown);
      }
      final alive = result?.redirected ?? false;
      return (
        alive: alive,
        support: alive
            ? NatCapabilitySupport.supported
            : NatCapabilitySupport.unknown,
      );
    }

    final immediate = await sample(Duration.zero);
    if (!measure) return (null, immediate.support);
    if (immediate.alive != true) {
      warnings.add('无法确认 RESPONSE-PORT 重定向，映射存活时间未测得。');
      return (null, immediate.support);
    }

    var low = Duration.zero;
    var high = settings.maxBindingLifetimeProbe;
    var idle = settings.initialBindingLifetimeProbe;
    while (true) {
      final result = await sample(idle);
      log('映射存活探测 ${idle.inMilliseconds} ms：${result.alive}');
      if (result.alive == null) return (null, NatCapabilitySupport.supported);
      if (result.alive!) {
        low = idle;
        if (low == settings.maxBindingLifetimeProbe) {
          warnings.add('映射在探测上限 ${low.inMilliseconds} ms 时仍有效，结果为下限。');
          break;
        }
        if (idle == settings.initialBindingLifetimeProbe &&
            high == settings.maxBindingLifetimeProbe) {
          idle = high;
          continue;
        }
      } else {
        high = idle;
      }
      if (high - low <= settings.bindingLifetimePrecision) break;
      idle = low + (high - low) ~/ 2;
    }

    if (low == Duration.zero) {
      warnings.add('映射存活时间低于当前探测精度。');
      return (null, NatCapabilitySupport.supported);
    }
    return (low, NatCapabilitySupport.supported);
  }

  Future<NatProbeStatus> _hairpin(
    StunUdpChannel primary,
    StunUdpChannel secondary,
    StunEndpoint target,
    StunEndpoint mapped,
  ) async {
    if (await _receiveHairpin(primary, secondary, mapped)) {
      log('收到单向回环 Binding 请求。');
      return NatProbeStatus.yes;
    }

    // Each socket must send to the other mapping before an endpoint-dependent
    // filter can admit traffic in both directions.
    final primaryMapping = (await _exchange(primary, target))?.reply.mapped;
    final secondaryMapping = (await _exchange(secondary, target))?.reply.mapped;
    if (primaryMapping != null &&
        secondaryMapping != null &&
        primaryMapping.address == secondaryMapping.address &&
        primaryMapping != secondaryMapping &&
        await _receiveHairpin(
          primary,
          secondary,
          primaryMapping,
          reverseTarget: secondaryMapping,
        )) {
      log('双向回环：两个套接字均收到匹配的 Binding 请求。');
      return NatProbeStatus.yes;
    }
    warnings.add('未确认回环测试数据；回环、过滤或链路丢包均可能影响此次结果。');
    return NatProbeStatus.undetermined;
  }

  Future<bool> _receiveHairpin(
    StunUdpChannel primary,
    StunUdpChannel secondary,
    StunEndpoint target, {
    StunEndpoint? reverseTarget,
  }) async {
    final inbound = _packet(const {});
    final outbound = reverseTarget == null ? null : _packet(const {});
    final received = Completer<void>();
    var primaryReceived = false;
    var secondaryReceived = outbound == null;

    bool matches(StunTransactionRequest request, Datagram datagram) =>
        request.matches(datagram.data) &&
        ByteData.sublistView(datagram.data).getUint16(0) ==
            stunBindingRequestType;

    void completeWhenReady() {
      if (primaryReceived && secondaryReceived && !received.isCompleted) {
        received.complete();
      }
    }

    primary.receive = (datagram) {
      if (matches(inbound, datagram)) {
        primaryReceived = true;
        completeWhenReady();
      }
    };
    if (outbound != null) {
      secondary.receive = (datagram) {
        if (matches(outbound, datagram)) {
          secondaryReceived = true;
          completeWhenReady();
        }
      };
    }
    try {
      final deadline = Stopwatch()..start();
      do {
        secondary.send(inbound.bytes, target);
        if (outbound != null) primary.send(outbound.bytes, reverseTarget!);
        final remaining = settings.requestTimeout - deadline.elapsed;
        final wait =
            outbound != null && remaining > const Duration(milliseconds: 100)
            ? const Duration(milliseconds: 100)
            : remaining;
        if (await received.future
            .then((_) => true)
            .timeout(wait, onTimeout: () => false)) {
          return true;
        }
      } while (outbound != null && deadline.elapsed < settings.requestTimeout);
      return false;
    } on SocketException {
      return false;
    } finally {
      primary.receive = null;
      if (outbound != null) secondary.receive = null;
    }
  }

  Future<(NatProbeStatus, NatCapabilitySupport)> _fragment(
    StunUdpChannel channel,
    StunEndpoint target,
  ) async {
    if (settings.fragmentPaddingBytes == 0) {
      return (NatProbeStatus.undetermined, NatCapabilitySupport.unknown);
    }
    final reply = (await _exchange(
      channel,
      target,
      attributes: {
        stunPaddingAttribute: Uint8List(settings.fragmentPaddingBytes),
      },
    ))?.reply;
    if (reply?.rejects(stunPaddingAttribute) == true) {
      return (NatProbeStatus.unsupported, NatCapabilitySupport.unsupported);
    }
    if (reply?.success == true) {
      warnings.add('带 PADDING 的 UDP 请求成功，实际是否发生 IP 分片取决于路径 MTU。');
      return (
        NatProbeStatus.yes,
        reply!.has(stunPaddingAttribute)
            ? NatCapabilitySupport.supported
            : NatCapabilitySupport.unknown,
      );
    }
    if (reply == null) {
      final control = (await _exchange(channel, target))?.reply;
      if (control?.success == true) {
        return (NatProbeStatus.no, NatCapabilitySupport.unknown);
      }
    }
    return (NatProbeStatus.undetermined, NatCapabilitySupport.unknown);
  }

  NatLegacyType _legacy(
    bool? natted,
    NatMappingBehavior mapping,
    NatFilteringBehavior filtering,
  ) {
    if (natted == false) {
      return switch (filtering) {
        NatFilteringBehavior.endpointIndependent => NatLegacyType.openInternet,
        NatFilteringBehavior.addressDependent ||
        NatFilteringBehavior.addressAndPortDependent =>
          NatLegacyType.symmetricUdpFirewall,
        _ => NatLegacyType.unknown,
      };
    }
    if (natted != true) return NatLegacyType.unknown;
    if (mapping == NatMappingBehavior.addressDependent ||
        mapping == NatMappingBehavior.addressAndPortDependent) {
      return NatLegacyType.symmetric;
    }
    if (mapping != NatMappingBehavior.endpointIndependent) {
      return NatLegacyType.unknown;
    }
    return switch (filtering) {
      NatFilteringBehavior.endpointIndependent => NatLegacyType.fullCone,
      NatFilteringBehavior.addressDependent => NatLegacyType.restrictedCone,
      NatFilteringBehavior.addressAndPortDependent =>
        NatLegacyType.portRestrictedCone,
      _ => NatLegacyType.unknown,
    };
  }
}
