import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'dart:async';
import 'dart:io';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

import 'controlled_probe.dart';
import 'signaling_client.dart';

class ActiveProbePage extends StatefulWidget {
  const ActiveProbePage({super.key});

  @override
  State<ActiveProbePage> createState() => _ActiveProbePageState();
}

class _ActiveProbePageState extends State<ActiveProbePage> {
  final _server = TextEditingController();
  final _seconds = TextEditingController(text: '0');
  final _address = TextEditingController();
  final _port = TextEditingController(text: '0');
  SignalingClient? _client;
  void Function()? _cancelSocket;
  bool _busy = false;
  String? _error;
  ControlledProbeResult? _result;
  ProbeTransport _transport = ProbeTransport.udp;

  Map<String, Object?> get _values {
    final result = _result!;
    return {
      '传输': _transport.name.toUpperCase(),
      '本地源端口': result.localPort,
      '节点任务状态': result.observation['status'],
      '节点观测地址': result.observation['observedAddress'],
      '节点观测端口': result.observation['observedPort'],
      '客户端收到验证回包': result.elapsed == null ? '未收到' : '已收到',
      '从发送到收到回包': switch (result.elapsed) {
        final Duration duration => '${duration.inMilliseconds} ms',
        _ => null,
      },
    };
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    SignalingClient? client;
    PairingSession? session;
    try {
      final idle = int.tryParse(_seconds.text.trim());
      final port = int.tryParse(_port.text.trim());
      final source = _address.text.trim();
      final address = source.isEmpty ? null : InternetAddress.tryParse(source);
      if (idle == null ||
          idle < 0 ||
          idle > 120 ||
          port == null ||
          port < 0 ||
          port > 65535 ||
          (source.isNotEmpty && address == null)) {
        throw const FormatException('请检查本地 IP、端口和等待秒数。');
      }
      client = SignalingClient(_server.text);
      _client = client;
      final active = await client.create();
      session = active;
      if (!mounted || _client != client) return;
      final result = await runControlledProbe(
        client: client,
        session: active,
        idle: Duration(seconds: idle),
        transport: _transport,
        bindAddress: address,
        bindPort: port,
        onCancel: (close) {
          if (_client == client) {
            _cancelSocket = close;
          } else {
            close();
          }
        },
      );
      if (mounted && _client == client) setState(() => _result = result);
    } catch (error) {
      if (mounted && _client == client) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (client != null && session != null) {
        try {
          await client.end(session).timeout(const Duration(seconds: 2));
        } catch (_) {
          // Server lease expiry still expires the ticket.
        }
      }
      client?.close();
      if (_client == client) {
        _client = null;
        _cancelSocket = null;
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  void _cancel() {
    _cancelSocket?.call();
    _client?.close();
    _client = null;
    if (mounted) {
      setState(() {
        _busy = false;
        _error = '探测已取消。';
      });
    }
  }

  @override
  void dispose() {
    _cancelSocket?.call();
    _client?.close();
    _server.dispose();
    _seconds.dispose();
    _address.dispose();
    _port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WorkspacePanes(
    primary: [
      const WorkspaceHeader('受控回包', description: '分别核对服务端发送和本机接收。'),
      DiagnosticPanel(
        title: '受控探测',
        children: [
          const Text('向受控节点登记本机地址后，分别记录节点是否发送和本机是否收到回包。'),
          TextField(
            controller: _server,
            enabled: !_busy,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: '探测服务 HTTPS 地址',
              suffixIcon: ServerPicker(
                kinds: const {NodeKind.signaling},
                controller: _server,
                enabled: !_busy,
              ),
            ),
          ),
          DropdownButtonFormField<ProbeTransport>(
            isExpanded: true,
            initialValue: _transport,
            decoration: const InputDecoration(labelText: '传输方式'),
            items: [
              for (final transport in ProbeTransport.values)
                DropdownMenuItem(
                  value: transport,
                  child: Text(transport.name.toUpperCase()),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) {
                    if (value != null) {
                      setState(() {
                        _transport = value;
                        _result = null;
                      });
                    }
                  },
          ),
          TextField(
            controller: _address,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: '本地绑定 IP（可选）'),
          ),
          TextField(
            controller: _port,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '本地端口（0 为自动）'),
          ),
          TextField(
            controller: _seconds,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '回包延迟（0–120 秒）'),
          ),
          if (_busy) const WorkspaceProgress(label: '正在处理'),
          M3EButton.filled(
            onPressed: _busy ? _cancel : () => unawaited(_run()),
            child: Text(_busy ? '取消探测' : '开始探测'),
          ),
        ],
      ),
    ],
    emptySupporting: '开始后在此查看等待状态、结果与证据。',
    supporting: [
      if (_error case final String error) DiagnosticError(error),
      if (_result != null)
        DiagnosticPanel(
          title: '回包观测',
          children: [
            DiagnosticValues(_values),
            OutlinedButton(
              onPressed: () => saveDiagnostic(context, '受控探测', _values),
              child: const Text('保存结果'),
            ),
          ],
        ),
    ],
  );
}
