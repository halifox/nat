import 'dart:io';

import 'package:duo_kit/duo_kit.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

class HistoryPage extends HookWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final history = DiagnosticHistory.instance;
    final load = useMemoized(history.load);
    final loaded = useFuture(load);
    useListenable(history);
    final selected = useState<Set<DiagnosticRecord>>({});
    final exporting = useState(false);
    final filter = useState('');
    final records = history.records.where((record) {
      final query = filter.value.trim().toLowerCase();
      return '${record.network} ${record.title}'.toLowerCase().contains(query);
    }).toList();
    final compare = history.records.where(selected.value.contains).toList();

    final compact = WorkspaceViewport.usesBottomActions(context);
    final actions = <Widget>[
      OutlinedButton.icon(
        onPressed: () => context.push('/reports/import'),
        icon: const Icon(Icons.upload_file_outlined),
        label: const Text('导入报告'),
      ),
      if (compare.isEmpty) const Text('勾选报告后可导出，勾选两份可对比。'),
      if (compare.isNotEmpty)
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (compare.length == 2)
              M3EButton.filled(
                icon: const Icon(Icons.compare_arrows),
                label: const Text('对比所选报告'),
                onPressed: () => context.push(
                  Uri(
                    path: '/reports/compare',
                    queryParameters: {
                      'first': compare.first.id,
                      'second': compare.last.id,
                    },
                  ).toString(),
                ),
              ),
            M3EButton.tonal(
              icon: const Icon(Icons.copy),
              label: const Text('复制 JSON'),
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: history.encode(compare)),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('已复制报告 JSON')));
                }
              },
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('导出 JSON 文件'),
              onPressed: exporting.value
                  ? null
                  : () async {
                      exporting.value = true;
                      try {
                        if (Platform.isAndroid) {
                          final saved =
                              await DiagnosticHistory.exportToAndroidDocuments(
                                history.encode(compare),
                              );
                          if (saved && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('已导出报告')),
                            );
                          }
                          return;
                        }
                        final file = await history.export(compare);
                        if (context.mounted) {
                          await showDialog<void>(
                            context: context,
                            anchorPoint: FoldAnchor.content.resolvePoint(
                              context,
                            ),
                            builder: (context) => AlertDialog(
                              title: const Text('已导出报告'),
                              content: SelectableOutput(file.path),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('关闭'),
                                ),
                              ],
                            ),
                          );
                        }
                      } catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('导出失败：$error')),
                          );
                        }
                      } finally {
                        if (context.mounted) exporting.value = false;
                      }
                    },
            ),
          ],
        ),
    ];
    final workspace = WorkspacePanes(
      primary: [
        const WorkspaceHeader('诊断记录', description: '查找结论或选取两个时点进行对比。'),
        if (loaded.hasError) DiagnosticError('无法读取历史：${loaded.error}'),
        if (loaded.connectionState != ConnectionState.done)
          const WorkspaceProgress(label: '正在处理'),
        TextField(
          onChanged: (value) => filter.value = value,
          decoration: const InputDecoration(
            labelText: '搜索工具或网络名称',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        if (compact && compare.isEmpty) ...actions,
        if (records.isEmpty &&
            loaded.connectionState == ConnectionState.done &&
            !loaded.hasError)
          Text(
            filter.value.trim().isEmpty ? '还没有报告。运行检测或导入一份已有报告。' : '没有匹配的报告。',
          ),
        for (final record in records)
          Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Checkbox(
                  semanticLabel: '选择 ${record.network} · ${record.title}',
                  value: selected.value.contains(record),
                  onChanged:
                      !selected.value.contains(record) && compare.length >= 2
                      ? null
                      : (active) {
                          final next = {...selected.value};
                          if (active == true) {
                            next.add(record);
                          } else {
                            next.remove(record);
                          }
                          selected.value = next;
                        },
                ),
                title: Text('${record.network} · ${record.title}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/reports/${record.id}'),
                subtitle: Text(_reportTime(context, record.time)),
              ),
              const Divider(height: 1),
            ],
          ),
      ],
      supporting: [if (!compact) WorkspaceSection('报告操作', children: actions)],
    );
    return Column(
      children: [
        Expanded(child: workspace),
        if (compact &&
            compare.isNotEmpty &&
            MediaQuery.viewInsetsOf(context).bottom == 0)
          WorkspaceActions(children: actions.skip(1).toList()),
      ],
    );
  }
}

class ReportComparisonPage extends HookWidget {
  const ReportComparisonPage({
    required this.first,
    required this.second,
    super.key,
  });

  final String? first;
  final String? second;

  @override
  Widget build(BuildContext context) {
    final history = DiagnosticHistory.instance;
    final loaded = useFuture(useMemoized(history.load));
    if (loaded.connectionState != ConnectionState.done) {
      return const Center(child: CircularProgressIndicator());
    }
    final a = history.records.where((item) => item.id == first).firstOrNull;
    final b = history.records.where((item) => item.id == second).firstOrNull;
    if (a == null || b == null || a.id == b.id) {
      return DiagnosticLayout(
        children: [
          const DiagnosticError('请选择两份有效报告。'),
          TextButton(
            onPressed: () => context.go('/reports'),
            child: const Text('返回报告列表'),
          ),
        ],
      );
    }
    final (older, newer) = a.time.isAfter(b.time) ? (b, a) : (a, b);
    final left = _comparisonValues(older.values);
    final right = _comparisonValues(newer.values);
    const conditions = ['服务器', '行为节点', '地址族', '传输方式'];
    final changes = {
      for (final name in {...left.keys, ...right.keys})
        if (!conditions.contains(name) && left[name] != right[name])
          name: '${left[name] ?? '未记录'} → ${right[name] ?? '未记录'}',
    };
    final comparisons = {
      '检测工具': (older.title, newer.title),
      '网络备注': (older.network, newer.network),
      for (final key in conditions)
        if (left.containsKey(key) || right.containsKey(key))
          key: (left[key], right[key]),
    };
    return WorkspacePanes(
      primary: [
        WorkspaceHeader(
          '从较早记录到较新记录',
          description:
              '${_reportTime(context, older.time)} → ${_reportTime(context, newer.time)}',
        ),
        WorkspaceSection(
          '变化项',
          children: [
            if (changes.isEmpty)
              const Text('已记录的对照字段一致。')
            else
              for (final change in changes.entries) ...[
                Text(change.key, style: Theme.of(context).textTheme.labelLarge),
                SelectableOutput(change.value),
                const Divider(height: 1),
              ],
          ],
        ),
      ],
      supporting: [
        WorkspaceSection(
          '测试条件',
          children: [
            for (final entry in comparisons.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.key),
                subtitle: Text(
                  entry.value.$1 == entry.value.$2
                      ? '${entry.value.$1}（相同）'
                      : '${entry.value.$1 ?? '未记录'} → ${entry.value.$2 ?? '未记录'}',
                ),
              ),
            const Divider(),
            for (final (label, record) in [('较早报告', older), ('较新报告', newer)])
              OutlinedButton(
                onPressed: () => context.push('/reports/${record.id}'),
                child: Text('打开$label'),
              ),
          ],
        ),
      ],
    );
  }
}

Map<String, Object?> _comparisonValues(Map<String, Object?> values) {
  return {
    for (final entry in values.entries)
      if (entry.value case {'汇总': final Map summary})
        for (final item in summary.entries)
          '${entry.key} · ${item.key}': item.value
      else if (entry.value is! List && entry.value is! Map)
        entry.key: entry.value,
  };
}

String _reportTime(BuildContext context, DateTime value) {
  final time = value.toLocal();
  return '${MaterialLocalizations.of(context).formatMediumDate(time)} · ${TimeOfDay.fromDateTime(time).format(context)}';
}
