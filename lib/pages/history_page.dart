import 'dart:io';

import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EProgressIndicator;
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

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

    return DiagnosticLayout(
      children: [
        if (loaded.hasError) DiagnosticError('无法读取历史：${loaded.error}'),
        if (loaded.connectionState != ConnectionState.done)
          const M3EProgressIndicator.linearWavy(semanticsLabel: '正在处理'),
        if (compare.isNotEmpty)
          DiagnosticPanel(
            title: '报告操作',
            children: [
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
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已复制报告 JSON')),
                        );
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
            ],
          ),
        DiagnosticPanel(
          title: '诊断记录',
          children: [
            TextField(
              onChanged: (value) => filter.value = value,
              decoration: const InputDecoration(
                labelText: '搜索工具或网络名称',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            TextButton.icon(
              onPressed: () => context.push('/reports/import'),
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('导入报告'),
            ),
            if (records.isEmpty &&
                loaded.connectionState == ConnectionState.done &&
                !loaded.hasError)
              const Text('暂无记录。在诊断结果页保存测试后，可在此选取两次结果对比。'),
            for (final record in records)
              CheckboxListTile(
                value: selected.value.contains(record),
                enabled: selected.value.contains(record) || compare.length < 2,
                onChanged: (active) {
                  final next = {...selected.value};
                  if (active == true) {
                    next.add(record);
                  } else {
                    next.remove(record);
                  }
                  selected.value = next;
                },
                title: Text('${record.network} · ${record.title}'),
                secondary: IconButton(
                  tooltip: '查看报告',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => context.push('/reports/${record.id}'),
                ),
                subtitle: Text(
                  '${MaterialLocalizations.of(context).formatMediumDate(record.time.toLocal())} · ${TimeOfDay.fromDateTime(record.time.toLocal()).format(context)}',
                ),
              ),
          ],
        ),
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
    final left = _comparisonValues(a.values);
    final right = _comparisonValues(b.values);
    final changes = {
      for (final name in {...left.keys, ...right.keys})
        if (left[name] != right[name])
          name: '${left[name] ?? '未记录'} → ${right[name] ?? '未记录'}',
    };
    return DiagnosticLayout(
      children: [
        DiagnosticPanel(
          title: '对比结果',
          children: [
            if (a.title != b.title ||
                a.network != b.network ||
                a.values['服务器'] != b.values['服务器'] ||
                a.values['行为节点'] != b.values['行为节点'])
              const Text('两份报告的工具、网络或节点配置有差异，请结合各自证据解释。'),
            if (changes.isEmpty)
              const Text('已记录的对照字段一致。')
            else
              DiagnosticValues(changes),
          ],
        ),
        DiagnosticColumns(
          children: [
            for (final record in [a, b])
              DiagnosticPanel(
                title: record.title,
                children: [
                  Text('${record.network} · ${record.time.toLocal()}'),
                  OutlinedButton(
                    onPressed: () => context.push('/reports/${record.id}'),
                    child: const Text('查看完整报告'),
                  ),
                ],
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
