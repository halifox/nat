import 'dart:async';
import 'dart:io';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

import 'controlled_probe.dart';
import 'inbound_pair.dart';

class InboundPairPage extends StatefulWidget {
  const InboundPairPage({super.key});

  @override
  State<InboundPairPage> createState() => _InboundPairPageState();
}

class _InboundPairPageState extends State<InboundPairPage> {
  final _bindAddress = TextEditingController();
  final _bindPort = TextEditingController(text: '0');
  final _externalAddress = TextEditingController();
  final _externalPort = TextEditingController();
  final _invite = TextEditingController();
  ProbeTransport _transport = ProbeTransport.tcp;
  InboundListener? _listener;
  InboundInvite? _verifiedInvite;
  InboundObservation? _result;
  VoidCallback? _cancelConnection;
  Timer? _countdown;
  bool _joining = false;
  bool _busy = false;
  int _operation = 0;
  String? _error;

  bool _isCurrent(int operation) => mounted && _operation == operation;

  int get _remaining {
    final expires = _listener?.invite.expiresAt;
    if (expires == null) return 0;
    return expires.difference(DateTime.now()).inSeconds.clamp(0, 120);
  }

  void _begin() {
    setState(() {
      _busy = true;
      _result = null;
      _verifiedInvite = null;
      _error = null;
      _listener = null;
    });
  }

  Future<void> _listen() async {
    final operation = ++_operation;
    _begin();
    InboundListener? opened;
    try {
      final bindText = _bindAddress.text.trim();
      final bindAddress = InternetAddress.tryParse(bindText);
      final bindPort = int.tryParse(_bindPort.text.trim());
      final externalText = _externalPort.text.trim();
      final externalPort = int.tryParse(externalText);
      if ((bindText.isNotEmpty && bindAddress == null) ||
          bindPort == null ||
          bindPort < 0 ||
          bindPort > 65535 ||
          (externalText.isNotEmpty &&
              (externalPort == null ||
                  externalPort < 1 ||
                  externalPort > 65535))) {
        throw const FormatException('请检查本地 IP、监听端口和外部端口。');
      }
      final address = InboundInvite.parseAdvertisedAddress(
        _externalAddress.text,
      );
      final listener = await InboundListener.open(
        transport: _transport,
        advertisedAddress: address,
        advertisedPort: externalPort,
        bindAddress: bindAddress,
        bindPort: bindPort,
      );
      opened = listener;
      if (!_isCurrent(operation)) return;
      setState(() => _listener = listener);
      _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_isCurrent(operation)) setState(() {});
      });
      final result = await listener.observation;
      if (_isCurrent(operation)) {
        setState(() {
          _result = result;
          if (result == null) {
            _error = '邀请已过期。这段时间内未收到匹配的验证请求。';
          }
        });
      }
    } catch (failure) {
      if (_isCurrent(operation)) setState(() => _error = failure.toString());
    } finally {
      await opened?.close();
      if (_isCurrent(operation)) {
        _countdown?.cancel();
        setState(() => _busy = false);
      }
    }
  }

  void _previewInvite() {
    try {
      final preview = InboundInvite.parse(_invite.text);
      setState(() {
        _verifiedInvite = preview;
        _result = null;
        _error = null;
      });
    } catch (failure) {
      setState(() {
        _verifiedInvite = null;
        _error = failure.toString();
      });
    }
  }

  Future<void> _connect(InboundInvite preview) async {
    final operation = ++_operation;
    _begin();
    setState(() => _verifiedInvite = preview);
    try {
      final result = await verifyInboundInvite(
        preview,
        onCancel: (close) {
          if (_isCurrent(operation)) {
            _cancelConnection = close;
          } else {
            close();
          }
        },
      );
      if (_isCurrent(operation)) {
        setState(() {
          _result = result;
          if (result == null) _error = '未收到与邀请及本次请求匹配的回执。';
        });
      }
    } catch (failure) {
      if (_isCurrent(operation)) setState(() => _error = failure.toString());
    } finally {
      if (_isCurrent(operation)) {
        _cancelConnection = null;
        setState(() => _busy = false);
      }
    }
  }

  void _release() {
    _operation++;
    _countdown?.cancel();
    _cancelConnection?.call();
    _cancelConnection = null;
    unawaited(_listener?.close());
  }

  void _cancel() {
    _release();
    setState(() {
      _busy = false;
      _error = '测试已取消。';
    });
  }

  @override
  void dispose() {
    _release();
    _bindAddress.dispose();
    _bindPort.dispose();
    _externalAddress.dispose();
    _externalPort.dispose();
    _invite.dispose();
    super.dispose();
  }

  Widget _listenerFields() => DiagnosticPanel(
    title: '监听设备',
    children: [
      const Text('在被测设备上启动监听。若使用网关端口映射，请填写已配置的外部 IP 和端口，并在另一网络验证。'),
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
                if (value != null) setState(() => _transport = value);
              },
      ),
      TextField(
        controller: _bindAddress,
        enabled: !_busy,
        decoration: const InputDecoration(labelText: '本地监听 IP（留空使用通配地址）'),
      ),
      TextField(
        controller: _bindPort,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: '本地监听端口（0 为自动）'),
      ),
      TextField(
        controller: _externalAddress,
        enabled: !_busy,
        decoration: const InputDecoration(labelText: '对端访问的 IPv4 或 IPv6 地址'),
      ),
      TextField(
        controller: _externalPort,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: '外部端口（留空沿用监听端口）'),
      ),
      M3EButton.filled(
        onPressed: _busy ? _cancel : () => unawaited(_listen()),
        child: Text(_busy ? '停止监听' : '启动监听'),
      ),
    ],
  );

  Widget _joiningFields() {
    final preview = _verifiedInvite;
    return DiagnosticPanel(
      title: '验证设备',
      children: [
        const Text('粘贴监听设备发来的邀请码，核对端点后发起一次验证。'),
        TextField(
          controller: _invite,
          enabled: !_busy,
          autocorrect: false,
          decoration: const InputDecoration(labelText: '入站邀请码'),
          onChanged: (_) => setState(() {
            _verifiedInvite = null;
            _result = null;
            _error = null;
          }),
        ),
        if (preview != null)
          DiagnosticValues({
            '目标端点': preview.endpoint,
            '传输': preview.transport.name.toUpperCase(),
            '邀请到期': preview.expiresAt.toLocal().toString(),
          }),
        M3EButton.filled(
          onPressed: _busy
              ? _cancel
              : preview == null
              ? _previewInvite
              : () => unawaited(_connect(preview)),
          child: Text(
            _busy
                ? '取消验证'
                : preview == null
                ? '解析邀请码'
                : '验证入站连接',
          ),
        ),
      ],
    );
  }

  Future<void> _copyInvite(InboundListener listener) async {
    await Clipboard.setData(ClipboardData(text: listener.invite.encode()));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已复制入站邀请码')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final listener = _listener;
    final result = _result;
    final resultValues = <String, Object?>{
      '角色': _joining ? '验证设备' : '监听设备',
      '传输': (_joining ? _verifiedInvite?.transport : listener?.invite.transport)
          ?.name
          .toUpperCase(),
      '本地监听地址': listener?.localEndpoint,
      '邀请目标端点': (listener?.invite ?? _verifiedInvite)?.endpoint,
      '观测到的对端': result?.endpoint,
      '验证时间': result?.at.toLocal().toString(),
      '连接与验证耗时': switch (result?.elapsed) {
        final Duration value => '${value.inMilliseconds} ms',
        _ => null,
      },
      '结果': _joining ? '收到匹配的独立连接回执' : '收到匹配的请求并发送回执',
    };
    return WorkspacePanes(
      primary: [
        const WorkspaceHeader('双端入站', description: '选择本机角色，用一次性邀请验证入站。'),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('监听设备')),
            ButtonSegment(value: true, label: Text('验证设备')),
          ],
          selected: {_joining},
          onSelectionChanged: _busy
              ? null
              : (value) => setState(() {
                  _joining = value.single;
                  _result = null;
                  _listener = null;
                  _verifiedInvite = null;
                  _error = null;
                }),
        ),
        if (_joining) _joiningFields() else _listenerFields(),
      ],
      emptySupporting: '开始后在此查看等待状态、结果与证据。',
      supporting: [
        if (_busy && listener != null)
          DiagnosticPanel(
            title: '等待独立入站验证',
            children: [
              DiagnosticValues({
                '实际监听': listener.localEndpoint,
                '邀请端点': listener.invite.endpoint,
                '剩余有效期': '$_remaining 秒',
              }),
              OutlinedButton(
                onPressed: () => unawaited(_copyInvite(listener)),
                child: const Text('复制一次性邀请码'),
              ),
            ],
          ),
        if (_busy) const WorkspaceProgress(label: '正在处理'),
        if (_error case final String error) DiagnosticError(error),
        if (result != null)
          DiagnosticPanel(
            title: '入站验证证据',
            children: [
              DiagnosticValues(resultValues),
              OutlinedButton(
                onPressed: () =>
                    saveDiagnostic(context, '双端入站验证', resultValues),
                child: const Text('保存结果'),
              ),
            ],
          ),
      ],
    );
  }
}
