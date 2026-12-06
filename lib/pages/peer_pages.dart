import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class DirectPage extends HookWidget {
  const DirectPage({super.key});

  @override
  Widget build(BuildContext context) {
    final server = useTextEditingController(text: defaultStunServer);
    final peer = useTextEditingController();
    final session = useState<DirectProbeSession?>(null);
    final activeSession = useRef<DirectProbeSession?>(null);
    final busy = useState(false);
    final testing = useState(false);
    final failure = useState<String?>(null);
    final results = useState<List<DirectProbeResult>>([]);
    useEffect(
      () => () {
        activeSession.value?.close();
      },
      const [],
    );

    Future<void> prepare() async {
      busy.value = true;
      failure.value = null;
      results.value = [];
      try {
        final previous = activeSession.value;
        activeSession.value = null;
        session.value = null;
        await previous?.close();
        final opened = await DirectProbeSession.open(server.text);
        if (!context.mounted) {
          await opened.close();
          return;
        }
        activeSession.value = opened;
        session.value = opened;
      } catch (error) {
        if (context.mounted) failure.value = error.toString();
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    Future<void> test(DirectProbeSession active) async {
      testing.value = true;
      failure.value = null;
      results.value = [];
      try {
        final report = await active.test(peer.text);
        if (context.mounted && activeSession.value == active) {
          results.value = report;
        }
      } catch (error) {
        if (context.mounted && activeSession.value == active) {
          failure.value = error.toString();
        }
      } finally {
        if (context.mounted) testing.value = false;
      }
    }

    final active = session.value;
    return WorkspacePanes(
      emptySupporting: '交换测试码并开始测试后，在此核对双向收发。',
      primary: [
        const WorkspaceHeader('手工 UDP 直连'),
        DiagnosticPanel(
          title: '双设备测试',
          children: [
            const Text(
              '两台设备各自生成测试码并交换。保持应用在前台，双方粘贴对方的码后，在 12 秒内都点击「开始直连测试」。测试码包含本机候选 IP 和端口。',
            ),
            TextField(
              controller: server,
              enabled: !busy.value && !testing.value,
              decoration: InputDecoration(
                labelText: '用于获取公网映射的 STUN 服务',
                suffixIcon: ServerPicker(
                  controller: server,
                  kinds: const {NodeKind.stun, NodeKind.behavior},
                  enabled: !busy.value && !testing.value,
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: M3EButton.tonal(
                onPressed: busy.value || testing.value ? null : prepare,
                icon: const Icon(Icons.key_outlined),
                label: Text(active == null ? '生成测试码' : '重新生成测试码'),
              ),
            ),
            if (busy.value || testing.value)
              const WorkspaceProgress(label: '正在处理'),
            if (testing.value) ...[
              const Text('正在发送 UDP 测试报文，等待对方回传…'),
              OutlinedButton(
                onPressed: () async {
                  final closing = activeSession.value;
                  activeSession.value = null;
                  await closing?.close();
                  if (context.mounted) {
                    session.value = null;
                    failure.value = '已取消测试，请重新生成测试码。';
                  }
                },
                child: const Text('取消直连测试'),
              ),
            ],
            if (failure.value != null) DiagnosticError(failure.value!),
            if (active != null)
              for (final notice in active.notices) Text(notice),
          ],
        ),
        if (active != null)
          DiagnosticColumns(
            children: [
              DiagnosticPanel(
                title: '本机测试码',
                children: [
                  SelectableOutput(active.code, maxLines: 5),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: active.code));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已复制本机测试码')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('复制测试码'),
                  ),
                ],
              ),
              DiagnosticPanel(
                title: '对端测试码',
                children: [
                  TextField(
                    controller: peer,
                    enabled: !testing.value,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 4096,
                    decoration: const InputDecoration(labelText: '粘贴另一台设备的测试码'),
                  ),
                  M3EButton.filled(
                    onPressed: testing.value ? null : () => test(active),
                    child: const Text('开始直连测试'),
                  ),
                ],
              ),
            ],
          ),
      ],
      supporting: [
        if (results.value.isNotEmpty)
          DiagnosticPanel(
            title: '双向 UDP 结果',
            children: [
              for (final result in results.value)
                ListTile(
                  leading: Icon(
                    result.roundTrip == null
                        ? Icons.hourglass_empty
                        : Icons.check_circle_outline,
                  ),
                  title: Text('${result.path} · ${result.endpoint}'),
                  subtitle: Text(
                    result.roundTrip == null
                        ? '未验证双向收发'
                        : '双向收发成功 · ${(result.roundTrip!.inMicroseconds / 1000).toStringAsFixed(1)} ms',
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => saveDiagnostic(context, '双设备直连', {
                  '双向连通路径':
                      '${results.value.where((result) => result.roundTrip != null).length} / ${results.value.length}',
                  for (final result in results.value)
                    '${result.path} · ${result.endpoint}':
                        result.roundTrip == null
                        ? '未验证'
                        : '${(result.roundTrip!.inMicroseconds / 1000).toStringAsFixed(1)} ms',
                }),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('保存结果'),
              ),
            ],
          ),
      ],
    );
  }
}

class TurnPage extends HookWidget {
  const TurnPage({super.key});

  @override
  Widget build(BuildContext context) {
    final server = useTextEditingController();
    final username = useTextEditingController();
    final password = useTextEditingController();
    final busy = useState(false);
    final failure = useState<String?>(null);
    final progress = useState<List<String>>([]);
    final result = useState<TurnProbeResult?>(null);
    final current = result.value;
    final values = {
      if (current != null) ...{
        'TURN 服务端点': current.server,
        '中继 A': current.firstRelay,
        '中继 B': current.secondRelay,
        '数据交换': '双向中继成功',
        '双向耗时':
            '${(current.roundTrip.inMicroseconds / 1000).toStringAsFixed(1)} ms',
      },
    };

    return WorkspacePanes(
      emptySupporting: '运行后查看协议步骤与双向中继结果。',
      primary: [
        const WorkspaceHeader('UDP TURN 回环'),
        DiagnosticPanel(
          title: 'UDP TURN 配置',
          children: [
            const Text('使用两次独立分配，在两个中继地址之间实际发送并回传测试数据。需要服务端允许这两个中继地址互相通信。'),
            TextField(
              controller: server,
              enabled: !busy.value,
              decoration: InputDecoration(
                labelText: 'TURN 服务地址',
                hintText: 'turn:example.net:3478',
                suffixIcon: ServerPicker(
                  controller: server,
                  kinds: const {NodeKind.turn},
                  enabled: !busy.value,
                ),
              ),
            ),
            DiagnosticColumns(
              children: [
                TextField(
                  controller: username,
                  enabled: !busy.value,
                  decoration: const InputDecoration(labelText: '用户名'),
                ),
                TextField(
                  controller: password,
                  enabled: !busy.value,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '密码'),
                ),
              ],
            ),
            if (busy.value) const WorkspaceProgress(label: '正在处理'),
            if (failure.value != null) DiagnosticError(failure.value!),
            Align(
              alignment: Alignment.centerLeft,
              child: M3EButton.filled(
                icon: const Icon(Icons.swap_horiz),
                label: const Text('测试 TURN 中继'),
                onPressed: busy.value
                    ? null
                    : () async {
                        busy.value = true;
                        failure.value = null;
                        result.value = null;
                        progress.value = [];
                        try {
                          final report = await probeTurn(
                            server.text,
                            username.text.trim(),
                            password.text,
                            onLog: (message) {
                              if (context.mounted) {
                                progress.value = [...progress.value, message];
                              }
                            },
                          );
                          if (context.mounted) result.value = report;
                        } catch (error) {
                          if (context.mounted) failure.value = error.toString();
                        } finally {
                          if (context.mounted) busy.value = false;
                        }
                      },
              ),
            ),
          ],
        ),
      ],
      supporting: [
        if (progress.value.isNotEmpty)
          DiagnosticPanel(
            title: '协议步骤',
            children: [for (final step in progress.value) Text(step)],
          ),
        if (current != null)
          DiagnosticPanel(
            title: '中继结果',
            children: [
              DiagnosticValues(values),
              OutlinedButton.icon(
                onPressed: () => saveDiagnostic(context, 'TURN 中继', values),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('保存结果'),
              ),
            ],
          ),
      ],
    );
  }
}
