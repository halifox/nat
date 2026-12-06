import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duo_kit/duo_kit.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'ice_probe.dart';
import 'pairing_controller.dart';

const _defaultStun = 'stun:stun.l.google.com:19302';

class PeerSessionPage extends StatefulWidget {
  const PeerSessionPage({
    super.key,
    this.sessionId,
    this.mode,
    this.initialInvite,
    this.initialServer,
    this.section,
  });

  final String? sessionId;
  final String? mode;
  final String? initialInvite;
  final String? initialServer;
  final String? section;

  @override
  State<PeerSessionPage> createState() => _PeerSessionPageState();
}

class _PeerSessionPageState extends State<PeerSessionPage> {
  final _controller = PairingController();
  late final _server = TextEditingController(text: widget.initialServer);
  final _stun = TextEditingController(text: _defaultStun);
  final _invite = TextEditingController();
  var _method = PairMethod.ice;
  var _policy = IcePathPolicy.automatic;
  late bool _join = widget.mode == 'join' || widget.initialInvite != null;
  String? _inputError;
  bool _stopping = false;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    final incoming = widget.initialInvite;
    if (incoming != null) _invite.text = incoming;
  }

  @override
  void dispose() {
    _controller.dispose();
    _server.dispose();
    _stun.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final value = await showDialog<String>(
      context: context,
      anchorPoint: FoldAnchor.controls.resolvePoint(context),
      builder: (_) => const _InviteScanner(),
    );
    if (value != null && mounted) {
      setState(() {
        _join = true;
        _invite.text = value;
      });
    }
  }

  void _start() {
    var server = _server.text.trim();
    String? invite;
    try {
      if (_join) {
        invite = _invite.text.trim();
        final uri = Uri.tryParse(invite);
        if (uri != null && uri.scheme == 'purenat' && uri.host == 'join') {
          server = uri.queryParameters['server'] ?? '';
          invite = uri.queryParameters['code'] ?? '';
          _method = uri.queryParameters['mode'] == 'udp'
              ? PairMethod.udp
              : PairMethod.ice;
          _policy = IcePathPolicy.values.firstWhere(
            (value) => value.name == uri.queryParameters['policy'],
            orElse: () => IcePathPolicy.automatic,
          );
          _server.text = server;
        }
        if (!RegExp(r'^[A-Za-z0-9-]{4,24}$').hasMatch(invite)) {
          throw const FormatException('请填写联测短码或完整邀请链接。');
        }
      }
      final stun = _stun.text.trim();
      if (stun.isEmpty && _policy != IcePathPolicy.relay) {
        throw const FormatException('请填写 STUN 服务地址。');
      }
      setState(() {
        _inputError = null;
        _stopped = false;
      });
      unawaited(
        _controller.start(
          server: server,
          stun: stun.startsWith('stun:') ? stun : 'stun:$stun',
          method: _method,
          policy: _policy,
          invite: invite,
        ),
      );
    } on FormatException catch (error) {
      setState(() => _inputError = error.message);
    }
  }

  Future<void> _stop() async {
    setState(() => _stopping = true);
    try {
      await _controller.stop();
    } finally {
      if (mounted) {
        setState(() {
          _stopping = false;
          _stopped = true;
        });
      }
    }
  }

  String _link(String code) => Uri(
    scheme: 'purenat',
    host: 'join',
    queryParameters: {
      'server': _server.text.trim(),
      'code': code,
      'mode': _method.name,
      'policy': _policy.name,
    },
  ).toString();

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已复制')));
    }
  }

  Widget _configuration() {
    final busy = _controller.busy;
    return WorkspaceSection(
      '会话配置',
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('创建')),
            ButtonSegment(value: true, label: Text('加入')),
          ],
          selected: {_join},
          onSelectionChanged: busy
              ? null
              : (selected) => setState(() => _join = selected.single),
        ),
        TextField(
          controller: _server,
          enabled: !busy,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: _join ? '信令服务地址（短码方式填写）' : '信令服务 HTTPS 地址',
            suffixIcon: ServerPicker(
              kinds: const {NodeKind.signaling},
              controller: _server,
              enabled: !busy,
            ),
          ),
        ),
        if (_join)
          TextField(
            controller: _invite,
            enabled: !busy,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: '短码或邀请链接',
              suffixIcon:
                  Platform.isAndroid || Platform.isIOS || Platform.isMacOS
                  ? IconButton(
                      onPressed: busy ? null : _scan,
                      tooltip: '扫描邀请二维码',
                      icon: const Icon(Icons.qr_code_scanner),
                    )
                  : null,
            ),
          ),
        TextField(
          controller: _stun,
          enabled: !busy,
          decoration: InputDecoration(
            labelText: 'STUN 服务',
            suffixIcon: ServerPicker(
              kinds: const {NodeKind.stun, NodeKind.behavior},
              controller: _stun,
              enabled: !busy,
            ),
          ),
        ),
        DropdownButtonFormField<PairMethod>(
          isExpanded: true,
          key: ValueKey(_method),
          initialValue: _method,
          decoration: const InputDecoration(labelText: '联测方式'),
          items: const [
            DropdownMenuItem(value: PairMethod.ice, child: Text('ICE 连通性')),
            DropdownMenuItem(value: PairMethod.udp, child: Text('协调 UDP 直连')),
          ],
          onChanged: busy
              ? null
              : (method) {
                  if (method != null) setState(() => _method = method);
                },
        ),
        if (_method == PairMethod.ice)
          DropdownButtonFormField<IcePathPolicy>(
            isExpanded: true,
            key: ValueKey(_policy),
            initialValue: _policy,
            decoration: const InputDecoration(labelText: '路径模式'),
            items: const [
              DropdownMenuItem(
                value: IcePathPolicy.automatic,
                child: Text('自动选择'),
              ),
              DropdownMenuItem(
                value: IcePathPolicy.direct,
                child: Text('只测直连'),
              ),
              DropdownMenuItem(value: IcePathPolicy.relay, child: Text('只测中继')),
            ],
            onChanged: busy
                ? null
                : (policy) {
                    if (policy != null) setState(() => _policy = policy);
                  },
          ),
        if (busy) const WorkspaceProgress(label: '正在处理'),
        M3EButton.filled(
          onPressed: _stopping
              ? null
              : busy
              ? _stop
              : _start,
          child: Text(
            _stopping
                ? '正在结束'
                : busy
                ? '结束会话'
                : (_join ? '加入会话' : '创建会话'),
          ),
        ),
      ],
    );
  }

  Widget _invitation(String code) => DiagnosticPanel(
    title: '邀请对端',
    children: [
      SelectableOutput(code, style: Theme.of(context).textTheme.headlineSmall),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: () => _copy(code),
            child: const Text('复制短码'),
          ),
          OutlinedButton(
            onPressed: () => _copy(_link(code)),
            child: const Text('复制邀请链接'),
          ),
          OutlinedButton(
            onPressed: () => showDialog<void>(
              context: context,
              anchorPoint: FoldAnchor.content.resolvePoint(context),
              builder: (context) => AlertDialog(
                title: const Text('邀请二维码'),
                content: SizedBox(
                  width: 250,
                  height: 250,
                  child: QrImageView(
                    data: _link(code),
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
            ),
            child: const Text('显示二维码'),
          ),
        ],
      ),
    ],
  );

  Map<String, Object?> _iceValues(IceProbe ice) {
    final samples = ice.samples;
    final durations = samples
        .map((sample) => sample.inMicroseconds / 1000)
        .toList();
    var differences = 0.0;
    for (var i = 1; i < durations.length; i++) {
      differences += (durations[i] - durations[i - 1]).abs();
    }
    return {
      '收集状态': ice.gatheringState,
      'ICE 连接状态': ice.connectionState,
      '数据通道': ice.dataReady ? '已打开' : '未打开',
      '发送探测': ice.sent,
      '收到对端探测': ice.received,
      '收到探测回执': ice.acknowledged,
      '待响应': ice.pending,
      '回执超时': ice.lost,
      '收到的乱序包': ice.outOfOrder,
      '已确认发送吞吐': switch (ice.verifiedLoadBitsPerSecond) {
        final double rate => '${(rate / 1000000).toStringAsFixed(2)} Mbit/s',
        _ => null,
      },
      '平均 RTT': durations.isEmpty
          ? null
          : '${(durations.reduce((a, b) => a + b) / durations.length).toStringAsFixed(2)} ms',
      '相邻 RTT 平均差': durations.length < 2
          ? null
          : '${(differences / (durations.length - 1)).toStringAsFixed(2)} ms',
    };
  }

  List<Widget> _iceDetails(IceProbe ice) {
    final values = _iceValues(ice);
    final encoder = const JsonEncoder.withIndent('  ');
    String label(Map<String, dynamic> pair) {
      final local = pair['local'];
      final remote = pair['remote'];
      final a = local is Map ? local['candidateType'] : null;
      final b = remote is Map ? remote['candidateType'] : null;
      return '${pair['selected'] == true ? '当前路径' : pair['state'] ?? '候选对'} · ${a ?? '—'} → ${b ?? '—'}';
    }

    return [
      DiagnosticPanel(
        title: 'ICE 状态与质量',
        children: [
          DiagnosticValues(values),
          if (ice.dataError case final String error) DiagnosticError(error),
          Wrap(
            spacing: 8,
            children: [
              if (_controller.busy && _controller.joined)
                OutlinedButton(
                  onPressed: _controller.restartIce,
                  child: const Text('重新收集 ICE 候选'),
                ),
              if (ice.dataReady)
                OutlinedButton(
                  onPressed: ice.loadRunning
                      ? null
                      : () => unawaited(ice.sampleLoad()),
                  child: Text(ice.loadRunning ? '正在测量 256 KiB 数据' : '采样吞吐'),
                ),
              OutlinedButton(
                onPressed: () => saveDiagnostic(context, 'ICE 联测', {
                  ...values,
                  '候选对': ice.candidatePairs,
                  '事件': _controller.events,
                }),
                child: const Text('保存结果'),
              ),
            ],
          ),
        ],
      ),
      DiagnosticPanel(
        title: '候选对与选路',
        children: [
          const Text('选中的候选对显示 ICE 的选路。探测回执用于确认实际传输了测试数据。'),
          if (ice.candidatePairs.isEmpty) const Text('当前引擎尚未返回候选对统计。'),
          for (final pair in ice.candidatePairs)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(label(pair)),
              children: [SelectableOutput(encoder.convert(pair))],
            ),
        ],
      ),
      DiagnosticColumns(
        children: [
          _candidatePanel('本地候选', ice.localCandidates),
          _candidatePanel('对端候选', ice.remoteCandidates),
        ],
      ),
    ];
  }

  Widget _candidatePanel(String label, List<String> candidates) =>
      DiagnosticPanel(
        title: label,
        children: [
          if (candidates.isEmpty) const Text('暂无候选。'),
          for (final candidate in candidates) SelectableOutput(candidate),
        ],
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final code = _controller.session?.code;
      final ice = _controller.ice;
      final udp = _controller.udpResults;
      final values = {
        for (final (index, result) in udp.indexed)
          '${index + 1}. ${result.path} · ${result.endpoint}':
              result.roundTrip == null
              ? '未确认'
              : '已双向收发 · ${result.roundTrip!.inMilliseconds} ms',
      };
      final verified =
          (ice?.acknowledged ?? 0) > 0 ||
          udp.any((path) => path.roundTrip != null);
      final status = switch ((
        verified,
        _stopping,
        _stopped,
        _inputError ?? _controller.error,
        _controller.busy,
        _controller.joined,
        code != null,
      )) {
        (_, true, _, _, _, _, _) => '正在结束会话',
        (_, _, true, _, _, _, _) => '会话已结束',
        (true, _, _, _, _, _, _) => '已验证数据往返',
        (_, _, _, final String _, _, _, _) => '连接未完成',
        (_, _, _, _, true, true, _) => '正在验证路径',
        (_, _, _, _, true, _, true) => '等待对端加入',
        (_, _, _, _, true, _, _) => '正在连接信令服务',
        _ => '等待开始',
      };
      return WorkspacePanes(
        primary: [
          WorkspaceHeader(_join ? '加入双端联测' : '创建双端联测'),
          if (widget.sessionId != null && _controller.session == null)
            const Text('会话凭证保留在发起设备的当前运行中。可用配对短码重新加入。'),
          _configuration(),
          if (_inputError case final String error) DiagnosticError(error),
          if (_controller.error case final String error) DiagnosticError(error),
        ],
        supporting: [
          Semantics(
            liveRegion: true,
            child: WorkspaceSection(
              '连接状态',
              children: [
                Text(status, style: Theme.of(context).textTheme.titleMedium),
                if (!verified) const Text('等待收到匹配的探测回执。'),
              ],
            ),
          ),
          if (code != null && _controller.busy && !_controller.joined)
            _invitation(code),
          if (ice != null) ..._iceDetails(ice),
          if (udp.isNotEmpty)
            DiagnosticPanel(
              title: '直连结果',
              children: [
                DiagnosticValues(values),
                OutlinedButton(
                  onPressed: () => saveDiagnostic(context, '协调 UDP 直连', values),
                  child: const Text('保存结果'),
                ),
              ],
            ),
          if (_controller.events.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('事件时间线'),
              children: [SelectableOutput(_controller.events.join('\n'))],
            ),
        ],
      );
    },
  );
}

class _InviteScanner extends StatefulWidget {
  const _InviteScanner();

  @override
  State<_InviteScanner> createState() => _InviteScannerState();
}

class _InviteScannerState extends State<_InviteScanner> {
  bool _selected = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('扫描邀请二维码'),
    content: SizedBox(
      width: 320,
      height: 320,
      child: MobileScanner(
        errorBuilder: (context, error) =>
            const Center(child: Text('无法启动相机。可复制邀请链接或手动输入短码。')),
        onDetect: (capture) {
          if (_selected) return;
          for (final barcode in capture.barcodes) {
            final value = barcode.rawValue;
            if (value != null && value.startsWith('purenat://join?')) {
              _selected = true;
              Navigator.pop(context, value);
              return;
            }
          }
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
    ],
  );
}
