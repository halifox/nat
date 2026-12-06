import 'package:nat_tester/widgets/workspace_header.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

import 'gateway_mapping.dart';
import 'network_evidence.dart';
import 'upnp_gateway.dart';

enum AdvancedNetworkMode {
  interfaces('网络接口'),
  dualStack('IPv4／IPv6 与 DNS64'),
  topology('NAT 拓扑线索'),
  portAllocation('端口分配与映射'),
  lifetime('UDP 映射寿命'),
  hairpin('NAT 回环'),
  gatewayMapping('网关临时端口映射');

  const AdvancedNetworkMode(this.label);
  final String label;
}

class AdvancedNetworkPage extends StatefulWidget {
  const AdvancedNetworkPage({
    this.mode = AdvancedNetworkMode.interfaces,
    super.key,
  });

  final AdvancedNetworkMode mode;

  @override
  State<AdvancedNetworkPage> createState() => _AdvancedNetworkPageState();
}

class _AdvancedNetworkPageState extends State<AdvancedNetworkPage> {
  final _server = TextEditingController(text: defaultStunServer);
  final _alternate = TextEditingController();
  final _source = TextEditingController();
  final _port = TextEditingController(text: '0');
  final _gateway = TextEditingController();
  final _wan = TextEditingController();
  final _https = TextEditingController();
  final _limit = TextEditingController(text: '60');
  final _gatewayResult = Completer<void>();
  List<InterfaceObservation>? _before;
  Map<String, Object?>? _result;
  String? _error;
  final List<String> _logs = [];
  bool _running = false;
  bool _saving = false;
  GatewayProtocol _gatewayProtocol = GatewayProtocol.pcp;
  MappedTransport _transport = MappedTransport.udp;
  InternetAddressType _family = InternetAddressType.any;

  AdvancedNetworkMode get _mode => widget.mode;

  @override
  void dispose() {
    if (!_gatewayResult.isCompleted) _gatewayResult.complete();
    for (final controller in [
      _server,
      _alternate,
      _source,
      _port,
      _gateway,
      _wan,
      _https,
      _limit,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return WorkspacePanes(
      emptySupporting: '运行后在此查看结果与证据。',
      primary: [
        WorkspaceHeader(
          _mode.label,
          description: switch (_mode) {
            AdvancedNetworkMode.interfaces => '查看本机接口的地址和类型。',
            AdvancedNetworkMode.dualStack => '分别观察双栈、DNS64 合成和 NAT64 可达性。',
            AdvancedNetworkMode.topology => '比较不同观测点的端口和地址。',
            AdvancedNetworkMode.portAllocation => '观察多次请求分配的外部端口。',
            AdvancedNetworkMode.lifetime => '在一段空闲时间后检查映射是否仍有效。',
            AdvancedNetworkMode.hairpin => '使用公网映射地址尝试返回本机。',
            AdvancedNetworkMode.gatewayMapping => '检查网关协议或申请可释放的短时映射。',
          },
        ),
        DiagnosticPanel(
          title: '测试配置',
          children: [
            ..._controls(),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                M3EButton.filled(
                  onPressed: _running ? null : () => _run(),
                  child: Text(switch (_mode) {
                    AdvancedNetworkMode.interfaces => '读取网络接口',
                    AdvancedNetworkMode.gatewayMapping => '申请 30 秒临时映射',
                    _ => '开始检测',
                  }),
                ),
                if (_mode == AdvancedNetworkMode.gatewayMapping)
                  OutlinedButton(
                    onPressed: _running ? null : () => _run(gatewayCheck: true),
                    child: const Text('检查协议支持'),
                  ),
                if (_running && _activeStop != null)
                  OutlinedButton(
                    onPressed: () {
                      final stop = _activeStop;
                      if (stop != null && !stop.isCompleted) stop.complete();
                    },
                    child: const Text('结束并撤销映射'),
                  ),
              ],
            ),
            if (_running) const WorkspaceProgress(label: '正在处理'),
            if (_error case final error?) DiagnosticError(error),
          ],
        ),
      ],
      supporting: [
        if (result != null)
          DiagnosticPanel(
            title: '观测结果',
            children: [
              DiagnosticValues({
                for (final entry in result.entries)
                  if (entry.value is! List && entry.value is! Map)
                    entry.key: entry.value,
              }),
              ExpansionTile(
                initiallyExpanded: _mode == AdvancedNetworkMode.interfaces,
                title: const Text('完整测试证据'),
                maintainState: true,
                children: [
                  SelectableOutput(
                    const JsonEncoder.withIndent('  ').convert(result),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _running || _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          try {
                            await saveDiagnostic(context, _mode.label, result);
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('保存到历史'),
                ),
              ),
            ],
          ),
        if (_logs.isNotEmpty)
          DiagnosticPanel(
            title: '事件记录',
            children: [SelectableOutput(_logs.join('\n'))],
          ),
      ],
    );
  }

  List<Widget> _controls() {
    if (_mode == AdvancedNetworkMode.interfaces) {
      return const [Text('读取本机接口名称、序号以及 IPv4／IPv6 地址。连续读取可比对可观察的地址变化。')];
    }
    if (_mode == AdvancedNetworkMode.gatewayMapping) {
      return [
        _field(_gateway, '本地网关 IPv4'),
        _field(_source, '本地接口 IPv4'),
        DropdownButtonFormField<GatewayProtocol>(
          isExpanded: true,
          initialValue: _gatewayProtocol,
          decoration: const InputDecoration(labelText: '网关协议'),
          onChanged: _running
              ? null
              : (value) => setState(() => _gatewayProtocol = value!),
          items: const [
            DropdownMenuItem(value: GatewayProtocol.pcp, child: Text('PCP')),
            DropdownMenuItem(
              value: GatewayProtocol.natPmp,
              child: Text('NAT-PMP'),
            ),
            DropdownMenuItem(
              value: GatewayProtocol.upnp,
              child: Text('UPnP IGD'),
            ),
          ],
        ),
        DropdownButtonFormField<MappedTransport>(
          isExpanded: true,
          initialValue: _transport,
          decoration: const InputDecoration(labelText: '应用监听协议'),
          onChanged: _running
              ? null
              : (value) => setState(() => _transport = value!),
          items: [
            for (final transport in MappedTransport.values)
              DropdownMenuItem(
                value: transport,
                child: Text(transport.name.toUpperCase()),
              ),
          ],
        ),
        const Text('应用在随机端口临时监听，15 秒后尝试撤销。网关分配结果与外部客户端能否连接分别判定。'),
      ];
    }
    return [
      _field(
        _server,
        'UDP STUN 服务器',
        nodes: {NodeKind.stun, NodeKind.behavior},
      ),
      if (_mode == AdvancedNetworkMode.dualStack)
        _field(_alternate, '仅发布 A 记录的受控 STUN 主机（可选）'),
      if (_mode == AdvancedNetworkMode.portAllocation)
        _field(_alternate, '第二个同地址族 STUN 节点'),
      if (_mode != AdvancedNetworkMode.dualStack) ...[
        _field(_source, '本地源 IP（可选）'),
        if (_mode != AdvancedNetworkMode.topology) ...[
          DropdownButtonFormField<InternetAddressType>(
            isExpanded: true,
            initialValue: _family,
            decoration: const InputDecoration(labelText: '地址族'),
            onChanged: _running
                ? null
                : (value) => setState(() => _family = value!),
            items: [
              for (final family in [
                InternetAddressType.any,
                InternetAddressType.IPv4,
                InternetAddressType.IPv6,
              ])
                DropdownMenuItem(
                  value: family,
                  child: Text(
                    family == InternetAddressType.any ? '自动' : family.name,
                  ),
                ),
            ],
          ),
          _field(_port, '本地 UDP 端口（0 为随机）', number: true),
        ],
      ],
      if (_mode == AdvancedNetworkMode.topology) ...[
        _field(_gateway, '本地网关 IPv4（可选，通过 NAT-PMP 查询）'),
        _field(_wan, '网关 WAN 地址（可选，手工观测值）'),
        _field(_https, 'HTTPS 公网地址服务 URL（可选，需要返回纯文本 IP）'),
      ],
      if (_mode == AdvancedNetworkMode.lifetime) ...[
        _field(_limit, '最长空闲测试秒数（1–120）', number: true),
        const Text('需要支持 RESPONSE-PORT 的节点。一个任务包含多个空闲样本，运行总时间可能超过单次空闲上限。'),
      ],
      if (_mode == AdvancedNetworkMode.hairpin)
        const Text('尝试通过公网映射在两个本机 UDP 套接字间传递匹配报文。单向无响应时再验证双向回环。'),
    ];
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool number = false,
    Set<NodeKind> nodes = const {},
  }) => TextField(
    controller: controller,
    enabled: !_running,
    keyboardType: number ? TextInputType.number : TextInputType.url,
    autocorrect: false,
    decoration: InputDecoration(
      labelText: label,
      suffixIcon: nodes.isEmpty
          ? null
          : ServerPicker(
              kinds: nodes,
              controller: controller,
              enabled: !_running,
            ),
    ),
  );

  Completer<void>? _activeStop;

  Future<void> _run({bool gatewayCheck = false}) async {
    setState(() {
      _running = true;
      _error = null;
      _result = null;
      _logs.clear();
    });
    final startedAt = DateTime.now();
    Timer? monitor;
    try {
      final before = await interfaceSnapshot();
      if (!mounted) return;
      var changedDuringRun = false;
      var checkingInterfaces = false;
      if (_mode != AdvancedNetworkMode.interfaces) {
        monitor = Timer.periodic(const Duration(seconds: 2), (timer) async {
          if (!mounted) {
            timer.cancel();
            return;
          }
          if (checkingInterfaces || changedDuringRun) return;
          checkingInterfaces = true;
          try {
            final changed = await interfaceChangedSince(before);
            if (changed == true && timer.isActive) {
              changedDuringRun = true;
              _log('运行期间观察到接口或地址变化。');
            }
          } finally {
            checkingInterfaces = false;
          }
        });
      }
      final values = await _observe(before, gatewayCheck);
      final baseline = _mode == AdvancedNetworkMode.interfaces
          ? _before
          : before;
      final changedAtEnd = baseline == null
          ? null
          : await interfaceChangedSince(baseline);
      final changed = changedDuringRun ? true : changedAtEnd;
      if (!mounted) return;
      setState(() {
        _before = before;
        _result = {
          ...values,
          '开始时间': startedAt.toIso8601String(),
          '结束时间': DateTime.now().toIso8601String(),
          '接口地址在对照快照中变化': changed,
          if (changed == true) '解释限制': '观察到接口或地址变化，请在稳定网络下复测。',
        };
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      monitor?.cancel();
      if (mounted) setState(() => _running = false);
    }
  }

  Future<Map<String, Object?>> _observe(
    List<InterfaceObservation> interfaces,
    bool gatewayCheck,
  ) async {
    final source = _parseAddress(_source.text);
    switch (_mode) {
      case AdvancedNetworkMode.interfaces:
        return {
          '接口': [
            for (final entry in interfaces)
              {
                '名称': entry.name,
                '接口序号': entry.index,
                '地址': entry.addresses
                    .map((address) => address.address)
                    .toList(),
              },
          ],
        };
      case AdvancedNetworkMode.dualStack:
        return checkDualStack(
          server: _server.text,
          nat64StunHost: ValueFormatters.optionalText(_alternate.text),
        );
      case AdvancedNetworkMode.portAllocation:
        if (_alternate.text.trim().isEmpty) {
          throw const FormatException('请填写第二个 STUN 节点。');
        }
        return comparePortAllocation(
          first: _server.text,
          second: _alternate.text,
          source: source,
          family: _family,
          sourcePort: _sourcePort(),
        );
      case AdvancedNetworkMode.topology:
        _parseAddress(_gateway.text);
        _parseAddress(_wan.text);
        return compareTopology(
          server: _server.text,
          source: source,
          gatewayText: _gateway.text,
          gatewayWanText: _wan.text,
          httpsObservation: _https.text.trim().isEmpty
              ? null
              : Uri.parse(_https.text.trim()),
        );
      case AdvancedNetworkMode.lifetime:
      case AdvancedNetworkMode.hairpin:
        return _observeExistingDetector(source);
      case AdvancedNetworkMode.gatewayMapping:
        final gateway = _parseAddress(_gateway.text);
        if (gateway == null ||
            source == null ||
            !interfaces.any(
              (interface) => interface.addresses.contains(source),
            )) {
          throw const FormatException('请填写本地网关以及当前设备确实持有的 IPv4 地址。');
        }
        if (gatewayCheck) return _checkGateway(gateway, source);
        return _gatewayTrial(gateway, source);
    }
  }

  Future<Map<String, Object?>> _observeExistingDetector(
    InternetAddress? source,
  ) async {
    final lifetime = _mode == AdvancedNetworkMode.lifetime;
    final limit = lifetime
        ? Duration(
            seconds: RangeError.checkValueInInterval(
              ValueFormatters.parseInt(_limit.text, fieldName: '最长空闲秒数'),
              1,
              120,
            ),
          )
        : const Duration(seconds: 1);
    final report = await NatDetector.fromUri(
      _server.text,
      localIp: source?.address,
      addressType: _family == InternetAddressType.any ? null : _family,
      localPort: _sourcePort(),
      initialBindingLifetimeProbe: lifetime
          ? const Duration(seconds: 1)
          : const Duration(milliseconds: 300),
      maxBindingLifetimeProbe: limit,
      bindingLifetimePrecision: lifetime
          ? const Duration(seconds: 1)
          : const Duration(milliseconds: 200),
      onLog: _log,
    ).detect();
    return {
      '节点': report.serverEndpoint,
      '本地端点': report.localAddress,
      '外部端点': report.mappedAddress,
      if (lifetime) ...{
        '确认可保持的空闲秒数': report.bindingLifetimeEstimate?.inMilliseconds == null
            ? null
            : report.bindingLifetimeEstimate!.inMilliseconds / 1000,
        '最长空闲测试秒数': limit.inSeconds,
        'RESPONSE-PORT': ValueFormatters.formatEnum(
          report.serverCapabilities.responsePort,
        ),
      } else
        '同机双 socket 回环': ValueFormatters.formatEnum(report.hairpinning),
      '观测': report.warnings,
      '证据日志': List<String>.of(_logs),
    };
  }

  Future<Map<String, Object?>> _checkGateway(
    InternetAddress gateway,
    InternetAddress source,
  ) async {
    final evidence = switch (_gatewayProtocol) {
      GatewayProtocol.pcp => await () async {
        await checkPcpGateway(gateway, source);
        return '网关接受 PCP ANNOUNCE';
      }(),
      GatewayProtocol.natPmp => (await natPmpExternalAddress(
        gateway,
        source: source,
      )).address,
      GatewayProtocol.upnp => await () async {
        final discovered = await UpnpGateway.discover(
          gateway: gateway,
          source: source,
        );
        return (await discovered.externalAddress()).address;
      }(),
    };
    return {
      '网关': gateway.address,
      '协议': _gatewayProtocol.name,
      '响应证据': evidence,
    };
  }

  Future<Map<String, Object?>> _gatewayTrial(
    InternetAddress gateway,
    InternetAddress source,
  ) async {
    final stop = Completer<void>();
    _activeStop = stop;
    RawDatagramSocket? udp;
    ServerSocket? tcp;
    GatewayLease? lease;
    StreamSubscription<Object?>? listener;
    String? cleanupError;
    try {
      final int port;
      if (_transport == MappedTransport.udp) {
        final socket = udp = await RawDatagramSocket.bind(source, 0);
        port = socket.port;
        listener = socket.listen((event) {
          if (event == RawSocketEvent.read) {
            while (socket.receive() != null) {}
          }
        });
      } else {
        final socket = tcp = await ServerSocket.bind(source, 0);
        port = socket.port;
        listener = socket.listen((connection) => connection.destroy());
      }
      if (_gatewayResult.isCompleted) return {};
      const duration = Duration(seconds: 30);
      lease = switch (_gatewayProtocol) {
        GatewayProtocol.pcp => await createPcpLease(
          gateway: gateway,
          source: source,
          localPort: port,
          transport: _transport,
          duration: duration,
        ),
        GatewayProtocol.natPmp => await createNatPmpLease(
          gateway: gateway,
          source: source,
          localPort: port,
          transport: _transport,
          duration: duration,
        ),
        GatewayProtocol.upnp =>
          await (await UpnpGateway.discover(
            gateway: gateway,
            source: source,
          )).createLease(
            localPort: port,
            transport: _transport,
            duration: duration,
          ),
      };
      _log(
        '网关分配 ${lease.externalAddress.address} 端口 ${lease.externalPort}，期限 ${lease.duration.inSeconds} 秒。',
      );
      await Future.any([
        stop.future,
        _gatewayResult.future,
      ]).timeout(const Duration(seconds: 15), onTimeout: () {});
    } finally {
      _activeStop = null;
      if (lease != null) {
        try {
          await lease.remove();
          _log('网关确认删除临时映射。');
        } on Object catch (failure) {
          cleanupError = '$failure';
          _log('未确认删除。原租约到期前可能继续存在：$failure');
        }
      }
      udp?.close();
      await tcp?.close();
      await listener?.cancel();
    }
    return {
      '网关': gateway.address,
      '协议': _gatewayProtocol.name,
      '传输': _transport.name,
      '网关外部地址': lease.externalAddress.address,
      '映射端口': lease.externalPort,
      '本地监听端口': lease.internalPort,
      '实际租约秒数': lease.duration.inSeconds,
      '外部可达性': '本次仅检查网关租约，使用双端或受控入站工具另行验证。',
      '撤销': cleanupError ?? '网关已确认',
    };
  }

  int _sourcePort() => RangeError.checkValueInInterval(
    ValueFormatters.parseInt(_port.text, fieldName: '本地 UDP 端口'),
    0,
    65535,
  );

  InternetAddress? _parseAddress(String value) {
    if (value.trim().isEmpty) return null;
    return InternetAddress.tryParse(value.trim()) ??
        (throw FormatException('无效的 IP 地址：$value'));
  }

  void _log(String message) {
    if (!mounted) return;
    setState(() {
      if (_logs.length >= 200) _logs.removeAt(0);
      _logs.add(message);
    });
  }
}
