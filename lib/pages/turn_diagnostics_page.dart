import 'package:nat_tester/diagnostics/turn_diagnostics.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

enum TurnDiagnosticsMode { single, transports, lifecycle }

class TurnDiagnosticsPage extends HookWidget {
  const TurnDiagnosticsPage({
    this.mode = TurnDiagnosticsMode.single,
    this.initialServer,
    super.key,
  });

  final TurnDiagnosticsMode mode;
  final String? initialServer;

  @override
  Widget build(BuildContext context) {
    final server = useTextEditingController(text: initialServer);
    final username = useTextEditingController();
    final password = useTextEditingController();
    final transport = useState<TurnTransport?>(null);
    final serverFamily = useState(TurnAddressFamily.auto);
    final relayTransport = useState(TurnRelayTransport.udp);
    final relayFamily = useState(TurnAddressFamily.auto);
    final diagnostics = useMemoized(TurnDiagnostics.new);
    useListenable(diagnostics);
    useEffect(() => diagnostics.dispose, [diagnostics]);
    final matrix = mode == TurnDiagnosticsMode.transports;
    final busy = diagnostics.busy;
    final progress = diagnostics.progress;
    final results = {
      for (final entry in diagnostics.results.entries)
        entry.key: switch (entry.value) {
          TurnDiagnosticSuccess(:final report) => _resultValues(report),
          TurnDiagnosticFailure(:final reason, :final unsupported) => {
            '状态': unsupported ? '不支持' : '失败',
            '原因': reason,
          },
        },
    };
    final status = switch (diagnostics.status) {
      TurnDiagnosticStatus.stopping => '正在停止并释放中继…',
      TurnDiagnosticStatus.cancelled => '已取消测试。',
      _ => null,
    };

    final title = switch (mode) {
      TurnDiagnosticsMode.single => 'TURN 中继验证',
      TurnDiagnosticsMode.transports => 'TURN 传输矩阵',
      TurnDiagnosticsMode.lifecycle => 'TURN 分配生命周期',
    };
    final saved = <String, Object?>{
      '客户端地址族': _familyName(serverFamily.value),
      '中继地址族': _familyName(relayFamily.value),
      '中继传输': relayTransport.value.name.toUpperCase(),
      '测试': results,
      '协议步骤': progress,
    };
    return WorkspacePanes(
      emptySupporting: '运行后在此查看结果与证据。',
      primary: [
        WorkspaceHeader(title, description: '使用两个独立的 TURN 分配，验证实际中继数据。'),
        DiagnosticPanel(
          title: '中继测试配置',
          children: [
            if (matrix) const Text('输入主机名可使用各传输的默认端口。输入主机名及端口可在同一端口比较传输。'),
            TextField(
              controller: server,
              enabled: !busy,
              decoration: InputDecoration(
                labelText: 'TURN 服务地址',
                suffixIcon: ServerPicker(
                  kinds: {NodeKind.turn},
                  controller: server,
                  enabled: !busy,
                ),
                hintText: matrix ? 'example.net' : 'turn:example.net:3478',
              ),
            ),
            DiagnosticColumns(
              children: [
                TextField(
                  controller: username,
                  enabled: !busy,
                  decoration: const InputDecoration(labelText: '用户名'),
                ),
                TextField(
                  controller: password,
                  enabled: !busy,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '密码'),
                ),
                if (!matrix)
                  DropdownButtonFormField<TurnTransport?>(
                    isExpanded: true,
                    initialValue: transport.value,
                    decoration: const InputDecoration(labelText: '客户端到服务器'),
                    items: [
                      const DropdownMenuItem(child: Text('跟随地址')),
                      for (final value in TurnTransport.values)
                        DropdownMenuItem(
                          value: value,
                          child: Text(value.name.toUpperCase()),
                        ),
                    ],
                    onChanged: busy ? null : (value) => transport.value = value,
                  ),
                DropdownButtonFormField<TurnRelayTransport>(
                  isExpanded: true,
                  initialValue: relayTransport.value,
                  decoration: const InputDecoration(labelText: '服务器到中继对端'),
                  onChanged: busy
                      ? null
                      : (value) => relayTransport.value =
                            value ?? TurnRelayTransport.udp,
                  items: const [
                    DropdownMenuItem(
                      value: TurnRelayTransport.udp,
                      child: Text('UDP'),
                    ),
                    DropdownMenuItem(
                      value: TurnRelayTransport.tcp,
                      child: Text('TCP（RFC 6062）'),
                    ),
                  ],
                ),
                _familyField(
                  '客户端地址族',
                  serverFamily.value,
                  busy
                      ? null
                      : (value) => serverFamily.value =
                            value ?? TurnAddressFamily.auto,
                ),
                _familyField(
                  '中继地址族',
                  relayFamily.value,
                  busy
                      ? null
                      : (value) =>
                            relayFamily.value = value ?? TurnAddressFamily.auto,
                ),
              ],
            ),
            if (busy) const WorkspaceProgress(label: '正在处理'),
            if (status case final message?) Text(message),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                M3EButton.filled(
                  onPressed: busy
                      ? null
                      : () => diagnostics.run(
                          server.text,
                          username.text.trim(),
                          password.text,
                          transports: matrix
                              ? TurnTransport.values
                              : [transport.value],
                          relayTransport: relayTransport.value,
                          serverFamily: serverFamily.value,
                          relayFamily: relayFamily.value,
                        ),
                  icon: const Icon(Icons.swap_horiz),
                  label: Text(matrix ? '测试传输矩阵' : '测试 TURN 中继'),
                ),
                if (busy)
                  M3EButton.outlined(
                    onPressed: diagnostics.cancel,
                    child: const Text('停止测试'),
                  ),
              ],
            ),
          ],
        ),
      ],
      supporting: [
        if (progress.isNotEmpty)
          DiagnosticPanel(
            title: '协议步骤',
            children: [for (final step in progress) SelectableOutput(step)],
          ),
        for (final entry in results.entries)
          DiagnosticPanel(
            title: entry.key,
            children: [DiagnosticValues(entry.value)],
          ),
        if (results.isNotEmpty && !busy)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => saveDiagnostic(context, title, saved),
              icon: const Icon(Icons.bookmark_add_outlined),
              label: const Text('保存结果'),
            ),
          ),
      ],
    );
  }

  static DropdownButtonFormField<TurnAddressFamily> _familyField(
    String label,
    TurnAddressFamily family,
    ValueChanged<TurnAddressFamily?>? onChanged,
  ) => DropdownButtonFormField(
    isExpanded: true,
    initialValue: family,
    decoration: InputDecoration(labelText: label),
    onChanged: onChanged,
    items: [
      for (final value in TurnAddressFamily.values)
        DropdownMenuItem(value: value, child: Text(_familyName(value))),
    ],
  );

  static String _familyName(TurnAddressFamily family) => switch (family) {
    TurnAddressFamily.auto => '自动',
    TurnAddressFamily.ipv4 => 'IPv4',
    TurnAddressFamily.ipv6 => 'IPv6',
  };

  static Map<String, Object?> _resultValues(TurnProbeResult report) => {
    '状态': '双向中继成功',
    '服务端点': report.server,
    '客户端到服务器': report.transport.name.toUpperCase(),
    '服务器到中继对端': report.relayTransport.name.toUpperCase(),
    '中继 A': report.firstRelay,
    '中继 B': report.secondRelay,
    if (report.relayTransport == TurnRelayTransport.udp) ...{
      'Send/Data 双向耗时': _milliseconds(report.sendDataRoundTrip),
      'ChannelData 双向耗时': _milliseconds(report.channelDataRoundTrip),
    } else
      'TCP 数据连接双向耗时': _milliseconds(report.tcpRelayRoundTrip),
    '中继 A 初始租期': _seconds(report.initialLifetime),
    '中继 A 续租后租期': _seconds(report.refreshedLifetime),
    '释放': report.releaseConfirmed == true ? '服务端确认' : '未收到全部确认',
  };

  static String? _milliseconds(Duration? duration) => duration == null
      ? null
      : '${(duration.inMicroseconds / 1000).toStringAsFixed(1)} ms';

  static String? _seconds(Duration? duration) =>
      duration == null ? null : '${duration.inSeconds} 秒';
}
