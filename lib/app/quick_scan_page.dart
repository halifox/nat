import 'dart:async';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton, M3EButtonSize, M3ETheme, M3EThemeData;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/app/quick_scan.dart';
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:nat_tester/reports/copy_report_summary.dart';
import 'package:nat_tester/reports/diagnostic_findings.dart';
import 'package:nat_tester/reports/report_findings.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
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
    builder: (context, _) {
      final compact = WorkspaceViewport.usesBottomActions(context);
      final pinActions =
          compact && MediaQuery.viewInsetsOf(context).bottom == 0;
      final action = _StartAction(
        size: compact ? M3EButtonSize.sm : M3EButtonSize.md,
        running: _scan.active,
        onPressed: _scan.active && _scan.record != null
            ? () => context.push('/diagnostics/run/${_scan.record!.id}')
            : _start,
      );
      return Column(
        children: [
          Expanded(
            child: WorkspacePanes(
              primary: [
                _ScanHero(action: pinActions ? null : action),
                ExpansionTile(
                  title: const Text('节点、地址族与预设'),
                  leading: const Icon(Icons.tune_rounded),
                  childrenPadding: const EdgeInsets.all(12),
                  initiallyExpanded: !widget.home,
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
                            PopupMenuItem(
                              value: preset,
                              child: Text(preset.name),
                            ),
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
                              if (value != null) {
                                setState(() => _family = value);
                              }
                            },
                    ),
                    TextButton(
                      onPressed: _scan.active ? null : _savePreset,
                      child: const Text('保存预设'),
                    ),
                  ],
                ),
              ],
              supporting: [
                if (widget.home) ...[
                  FutureBuilder<void>(
                    future: _historyLoad,
                    builder: (context, snapshot) => ListenableBuilder(
                      listenable: _history,
                      builder: (context, _) {
                        final recent = _history.records.firstOrNull;
                        return WorkspaceSection(
                          '最近报告',
                          children: [
                            if (snapshot.hasError)
                              const Text('暂时无法读取历史报告。')
                            else if (recent == null)
                              const Text('首次检测结束后，报告会显示在这里。')
                            else
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.description_outlined),
                                title: Text(recent.title),
                                subtitle: Text(recent.network),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () =>
                                    context.push('/reports/${recent.id}'),
                              ),
                            if (recent != null)
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: TextButton(
                                  onPressed: () => context.go('/reports'),
                                  child: const Text('查看全部报告'),
                                ),
                              ),
                            const Divider(),
                          ],
                        );
                      },
                    ),
                  ),
                  WorkspaceSection(
                    '专项排查',
                    children: [
                      for (final (label, description, path, icon) in const [
                        (
                          'NAT 诊断',
                          '检查映射和过滤行为',
                          '/tools/nat',
                          Icons.router_outlined,
                        ),
                        ('网络接口', '查看本机地址和路由', '/network', Icons.lan_outlined),
                        ('双端联测', '验证两个设备之间的路径', '/sessions', Icons.device_hub),
                      ])
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(icon),
                          title: Text(label),
                          subtitle: Text(description),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push(path),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (pinActions) WorkspaceActions(children: [action]),
        ],
      );
    },
  );
}

class _StartAction extends StatelessWidget {
  const _StartAction({
    required this.size,
    required this.running,
    required this.onPressed,
  });

  final M3EButtonSize size;
  final bool running;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => M3EButton.filled(
    size: size,
    icon: Icon(running ? Icons.timeline : Icons.play_arrow_rounded),
    label: Text(running ? '查看进行中的检测' : '开始检测'),
    onPressed: onPressed,
  );
}

class _ScanHero extends StatelessWidget {
  const _ScanHero({this.action});

  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final foreground = dark ? palette.onPrimaryContainer : palette.onPrimary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? palette.primaryContainer : palette.primary,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(8),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(action == null ? 24 : 32),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 18,
            children: [
              ExcludeSemantics(
                child: Row(
                  spacing: 6,
                  children: [
                    for (final (width, height) in const [
                      (10.0, 16.0),
                      (10.0, 29.0),
                      (10.0, 22.0),
                      (32.0, 7.0),
                      (8.0, 7.0),
                      (46.0, 7.0),
                    ])
                      Container(
                        width: width,
                        height: height,
                        decoration: BoxDecoration(
                          color: foreground.withValues(
                            alpha: width > 35 ? .45 : .85,
                          ),
                          borderRadius: BorderRadius.circular(50),
                        ),
                      ),
                  ],
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  '检查当前网络',
                  style:
                      (action == null
                              ? theme.textTheme.headlineLarge
                              : theme.textTheme.displayMedium)
                          ?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w800,
                          ),
                ),
              ),
              Text(
                '验证 UDP 是否可达，观察公网映射和 NAT 行为。',
                style: theme.textTheme.bodyLarge?.copyWith(color: foreground),
              ),
              if (action case final button?)
                M3ETheme(
                  data: M3EThemeData.fromMaterial(
                    theme.copyWith(
                      colorScheme: palette.copyWith(
                        primary: foreground,
                        onPrimary: dark
                            ? palette.primaryContainer
                            : palette.primary,
                      ),
                    ),
                  ),
                  child: button,
                ),
            ],
          ),
        ),
      ),
    );
  }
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
              const WorkspaceHeader('查找检测报告'),
              const Text('当前会话中没有这次检测。'),
              TextButton(
                onPressed: () => context.go('/reports/$id'),
                child: const Text('在历史中查找报告'),
              ),
            ],
          );
        }
        final compact = WorkspaceViewport.usesBottomActions(context);
        final status = scan.active
            ? (scan.cancelled ? '正在停止检测' : '正在检测')
            : runHeadline(record);
        final mainAction = scan.active
            ? M3EButton.outlined(
                onPressed: scan.cancelled ? null : scan.cancel,
                icon: const Icon(Icons.stop_rounded),
                label: Text(scan.cancelled ? '等待当前步骤结束' : '停止检测'),
              )
            : M3EButton.filled(
                onPressed: () => copyReportSummary(context, record),
                icon: const Icon(Icons.copy),
                label: const Text('复制去地址摘要'),
              );
        final next = scan.active ? null : diagnosticNextStep(record);
        return Column(
          children: [
            Expanded(
              child: WorkspacePanes(
                primary: [
                  Semantics(
                    liveRegion: true,
                    child: WorkspaceHeader(
                      status,
                      description: scan.active ? null : record.network,
                    ),
                  ),
                  if (scan.active) ...[
                    const WorkspaceProgress(label: '检测进行中'),
                    _RunSteps(scan),
                  ] else
                    ReportFindings(record),
                  if (scan.error case final message?) DiagnosticError(message),
                  if (!compact || scan.saved)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!compact) mainAction,
                        if (scan.saved)
                          M3EButton.outlined(
                            onPressed: () => context.go('/reports/$id'),
                            child: const Text('查看完整报告'),
                          ),
                      ],
                    ),
                ],
                supporting: [
                  if (next != null)
                    WorkspaceSection(
                      '继续排查',
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.troubleshoot_rounded),
                          title: Text(switch (next) {
                            '/tools/stun/capabilities' => '检查节点能力',
                            '/tools/sampling' => '比较其他节点',
                            '/tools/nat' => '复测 NAT 映射和过滤',
                            _ => '测量映射存活时间',
                          }),
                          subtitle: Text(switch (next) {
                            '/tools/stun/capabilities' => '确认当前节点能否提供行为发现所需的响应',
                            '/tools/sampling' => '用其他节点区分节点故障与网络可达性问题',
                            '/tools/nat' => '使用支持行为发现的节点补充证据',
                            _ => '在同一网络继续确认映射可保持多久',
                          }),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push(next),
                        ),
                        const Divider(),
                      ],
                    ),
                  WorkspaceSection(
                    '技术证据',
                    children: [
                      if (scan.steps.isEmpty) const Text('等待首个观测。'),
                      if (scan.steps.isNotEmpty)
                        ExpansionTile(
                          title: const Text('执行记录'),
                          children: [SelectableOutput(scan.steps.join('\n'))],
                        ),
                      if (!scan.active && scan.values.isNotEmpty)
                        ExpansionTile(
                          title: const Text('原始观测'),
                          children: [
                            SelectableOutput(
                              scan.values.entries
                                  .map((e) => '${e.key}  ${e.value}')
                                  .join('\n'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (compact) WorkspaceActions(children: [mainAction]),
          ],
        );
      },
    );
  }
}

class _RunSteps extends StatelessWidget {
  const _RunSteps(this.scan);

  final QuickScan scan;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, step) in scan.plannedSteps.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(switch (index.compareTo(scan.stepIndex)) {
            -1 => Icons.check_circle_outline,
            0 => Icons.radio_button_checked,
            _ => Icons.radio_button_unchecked,
          }),
          title: Semantics(
            liveRegion: index == scan.stepIndex,
            child: Text(step),
          ),
          subtitle: Text(switch (index.compareTo(scan.stepIndex)) {
            -1 => '已处理',
            0 => '正在运行',
            _ when scan.cancelled => '已取消',
            _ => '等待',
          }),
        ),
    ],
  );
}
