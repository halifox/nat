import 'dart:io';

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
          const LinearProgressIndicator(),
        if (compare.isNotEmpty)
          DiagnosticPanel(
            title: '报告操作',
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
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
        if (compare.isNotEmpty)
          DiagnosticColumns(
            children: [
              for (final record in compare)
                DiagnosticPanel(
                  title: '${record.network} · ${record.title}',
                  children: [
                    DiagnosticValues(_comparisonValues(record.values)),
                    ExpansionTile(
                      title: const Text('完整记录'),
                      children: [
                        SelectableOutput(history.encode([record])),
                      ],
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
