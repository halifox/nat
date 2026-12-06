import 'dart:async';

import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EProgressIndicator;
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton, M3EButtonSize;
import 'package:flutter/services.dart';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/app/quick_scan.dart';
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:nat_tester/reports/diagnostic_summary.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class QuickScanPage extends StatefulWidget {
  const QuickScanPage({super.key, this.preset, this.home = false});

  final String? preset;
  final bool home;

  @override
  State<QuickScanPage> createState() => _QuickScanPageState();
}

class _QuickScanPageState extends State<QuickScanPage> {
  final _server = TextEditingController(text: defaultBindingNode);
  final _behavior = TextEditingController(text: defaultBehaviorNode);
  final _label = TextEditingController();
  final _scan = QuickScan.instance;
  final _history = DiagnosticHistory.instance;
  late final _historyLoad = _history.load();
  QuickFamily _family = QuickFamily.both;

  @override
  void initState() {
    super.initState();
    final name = widget.preset;
    if (name == null) return;
    final preset = AppPreferences.instance.presets
        .where((item) => item.name == name)
        .firstOrNull;
    if (preset != null) {
      _server.text = preset.server;
      _behavior.text = preset.behaviorServer ?? defaultBehaviorNode;
      _family = preset.family;
    }
  }

  Future<void> _savePreset() async {
    final source = _server.text.trim();
    final name = _label.text.trim();
    try {
      if (name.isEmpty ||
          source.isEmpty ||
          source.contains('@') ||
          _behavior.text.contains('@')) {
        throw const FormatException('请填写服务器和网络备注，服务器地址不能包含凭据。');
      }
      await AppPreferences.instance.savePreset(
        QuickPreset(
          name,
          source,
          _family,
          behaviorServer: _behavior.text.trim(),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('预设已保存。')));
      }
    } catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('保存失败：$failure')));
      }
    }
  }

  @override
  void dispose() {
    _server.dispose();
    _behavior.dispose();
    _label.dispose();
    super.dispose();
  }

  void _start() {
    unawaited(
      _scan.start(
        server: _server.text.trim(),
        behaviorServer: _behavior.text.trim(),
        label: _label.text.trim(),
        familyChoice: _family,
      ),
    );
    if (_scan.record case final record?) {
      context.push('/diagnostics/run/${record.id}');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _scan,
    builder: (context, _) => WorkspacePanes(
      primary: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 20,
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.tertiaryContainer,
                foregroundColor: Theme.of(
                  context,
                ).colorScheme.onTertiaryContainer,
                child: const Icon(Icons.network_check_rounded, size: 34),
              ),
              Text(
                '检查当前网络',
                style: Theme.of(
                  context,
                ).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                '验证 UDP 是否可达，并观察公网映射与 NAT 行为。',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  M3EButton.filled(
                    size: M3EButtonSize.lg,
                    icon: Icon(
                      _scan.active ? Icons.timeline : Icons.play_arrow,
                    ),
                    label: Text(_scan.active ? '查看进行中的检测' : '开始检测'),
                    onPressed: _scan.active && _scan.record != null
                        ? () => context.push(
                            '/diagnostics/run/${_scan.record!.id}',
                          )
                        : _start,
                  ),
                  if (_scan.saved)
                    TextButton(
                      onPressed: () =>
                          context.push('/reports/${_scan.record!.id}'),
                      child: const Text('查看最近报告'),
                    ),
                ],
              ),
            ],
          ),
        ),
        DiagnosticPanel(
          title: '检测配置',
          children: [
            ExpansionTile(
              title: const Text('节点与高级选项'),
              childrenPadding: const EdgeInsets.all(12),
              children: [
                if (AppPreferences.instance.presets.isNotEmpty)
                  PopupMenuButton<QuickPreset>(
                    tooltip: '选择预设',
                    enabled: !_scan.active,
                    onSelected: (preset) => setState(() {
                      _server.text = preset.server;
                      _behavior.text =
                          preset.behaviorServer ?? defaultBehaviorNode;
                      _family = preset.family;
                    }),
                    itemBuilder: (_) => [
                      for (final preset in AppPreferences.instance.presets)
                        PopupMenuItem(value: preset, child: Text(preset.name)),
                    ],
                    child: const ListTile(
                      title: Text('选择预设'),
                      trailing: Icon(Icons.expand_more),
                    ),
                  ),
                TextField(
                  controller: _server,
                  enabled: !_scan.active,
                  decoration: InputDecoration(
                    labelText: '基础 STUN 节点',
                    suffixIcon: ServerPicker(
                      kinds: {NodeKind.stun, NodeKind.behavior},
                      controller: _server,
                      enabled: !_scan.active,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _behavior,
                  enabled: !_scan.active,
                  decoration: InputDecoration(
                    labelText: 'NAT 行为节点（留空仅查基础映射）',
                    suffixIcon: ServerPicker(
                      kinds: {NodeKind.behavior},
                      controller: _behavior,
                      enabled: !_scan.active,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _label,
                  enabled: !_scan.active,
                  decoration: const InputDecoration(labelText: '网络备注（选填）'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<QuickFamily>(
                  isExpanded: true,
                  key: ValueKey(_family),
                  initialValue: _family,
                  decoration: const InputDecoration(labelText: '地址族'),
                  items: [
                    for (final family in QuickFamily.values)
                      DropdownMenuItem(
                        value: family,
                        child: Text(family.label),
                      ),
                  ],
                  onChanged: _scan.active
                      ? null
                      : (value) {
                          if (value != null) setState(() => _family = value);
                        },
                ),
                TextButton(
                  onPressed: _scan.active ? null : _savePreset,
                  child: const Text('保存预设'),
                ),
              ],
            ),
          ],
        ),
      ],
      supporting: [
        if (widget.home)
          FutureBuilder<void>(
            future: _historyLoad,
            builder: (context, _) => ListenableBuilder(
              listenable: _history,
              builder: (context, _) {
                final recent = _history.records.firstOrNull;
                if (recent == null || recent.id == _scan.record?.id) {
                  return const SizedBox.shrink();
                }
                return DiagnosticPanel(
                  title: '最近报告',
                  children: [
                    ListTile(
                      title: Text(recent.title),
                      subtitle: Text(recent.network),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/reports/${recent.id}'),
                    ),
                  ],
                );
              },
            ),
          ),
        if (widget.home)
          DiagnosticPanel(
            title: '继续排查',
            children: [
              ListTile(
                title: const Text('NAT 诊断'),
                onTap: () => context.push('/tools/nat'),
              ),
              ListTile(
                title: const Text('网络接口'),
                onTap: () => context.push('/network'),
              ),
              ListTile(
                title: const Text('双端联测'),
                onTap: () => context.go('/sessions'),
              ),
            ],
          ),
      ],
    ),
  );
}

class DiagnosticRunPage extends StatelessWidget {
  const DiagnosticRunPage({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final scan = QuickScan.instance;
    return ListenableBuilder(
      listenable: scan,
      builder: (context, _) {
        final record = scan.record;
        if (record == null || record.id != id) {
          return DiagnosticLayout(
            children: [
              const DiagnosticError('当前会话中没有这次检测。'),
              TextButton(
                onPressed: () => context.go('/reports/$id'),
                child: const Text('在历史中查找报告'),
              ),
            ],
          );
        }
        final details = scan.values;
        return WorkspacePanes(
          primary: [
            DiagnosticPanel(
              title: scan.active ? '正在检测' : details['运行状态'] ?? '检测结束',
              children: [
                if (scan.active) ...[
                  const M3EProgressIndicator.linearWavy(semanticsLabel: '正在处理'),
                  if (scan.steps.isNotEmpty) Text(scan.steps.last),
                  OutlinedButton(
                    onPressed: scan.cancelled ? null : scan.cancel,
                    child: Text(scan.cancelled ? '等待当前步骤结束' : '停止后续步骤'),
                  ),
                ],
                if (scan.error case final error?) DiagnosticError(error),
                if (!scan.active) ...[
                  SelectableOutput(diagnosticSummary(record)),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      M3EButton.filled(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: diagnosticSummary(record)),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('已复制摘要')),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('复制去地址摘要'),
                      ),
                      if (scan.saved)
                        OutlinedButton(
                          onPressed: () => context.go('/reports/$id'),
                          child: const Text('查看完整报告'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
            DiagnosticColumns(
              children: [
                for (final family in ['IPv4', 'IPv6'])
                  if (details.keys.any((key) => key.startsWith('$family ')))
                    DiagnosticPanel(
                      title: family,
                      children: [
                        DiagnosticValues({
                          for (final entry in details.entries)
                            if (entry.key.startsWith('$family '))
                              entry.key.substring(family.length + 1):
                                  entry.value,
                        }),
                      ],
                    ),
              ],
            ),
          ],
          supporting: [
            if (!scan.active)
              DiagnosticPanel(
                title: '继续排查',
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () =>
                            context.push('/tools/stun/capabilities'),
                        child: const Text('检查节点能力'),
                      ),
                      OutlinedButton(
                        onPressed: () => context.push('/tools/sampling'),
                        child: const Text('比较其他节点'),
                      ),
                      OutlinedButton(
                        onPressed: () => context.push('/tools/nat/lifetime'),
                        child: const Text('测量映射存活时间'),
                      ),
                    ],
                  ),
                ],
              ),
            if (scan.steps.isNotEmpty)
              ExpansionTile(
                title: const Text('执行证据'),
                children: [SelectableOutput(scan.steps.join('\n'))],
              ),
          ],
        );
      },
    );
  }
}
