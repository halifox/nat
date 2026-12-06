import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class ReportDetailPage extends StatefulWidget {
  const ReportDetailPage({super.key, required this.id});

  final String id;

  @override
  State<ReportDetailPage> createState() => _ReportDetailPageState();
}

class _ReportDetailPageState extends State<ReportDetailPage> {
  final _history = DiagnosticHistory.instance;
  late final _loading = _history.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loading,
    builder: (context, snapshot) {
      final record = _history.records
          .where((item) => item.id == widget.id)
          .firstOrNull;
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError || record == null) {
        return DiagnosticLayout(
          children: [
            DiagnosticError(snapshot.hasError ? '报告读取失败' : '报告不存在或已移除'),
            TextButton(
              onPressed: () => context.go('/history'),
              child: const Text('返回历史'),
            ),
          ],
        );
      }
      return DiagnosticLayout(
        children: [
          DiagnosticPanel(
            title: record.title,
            children: [
              Text('${record.network} · ${record.time.toLocal()}'),
              SelectableOutput(
                const JsonEncoder.withIndent('  ').convert(record.values),
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _copy(_history.encode([record])),
                    child: const Text('复制 JSON'),
                  ),
                  OutlinedButton(
                    onPressed: () => _copy(_csv(record)),
                    child: const Text('复制 CSV'),
                  ),
                  OutlinedButton(
                    onPressed: () => _saveCsv(record),
                    child: const Text('导出 CSV'),
                  ),
                  OutlinedButton(
                    onPressed: () => _copy(_redacted(record)),
                    child: const Text('复制去地址摘要'),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
    },
  );

  Future<void> _copy(String data) async {
    await Clipboard.setData(ClipboardData(text: data));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已复制报告')));
    }
  }

  String _csv(DiagnosticRecord record) {
    String cell(String value) {
      final safe = RegExp(r'^\s*[=+@-]').hasMatch(value) ? "'$value" : value;
      return '"${safe.replaceAll('"', '""')}"';
    }

    return [
      'field,value',
      for (final entry in record.values.entries)
        '${cell(entry.key)},${cell(jsonEncode(entry.value))}',
    ].join('\r\n');
  }

  String _redacted(DiagnosticRecord record) {
    const status = {
      '运行状态',
      'IPv4 可达性',
      'IPv6 可达性',
      'IPv4 映射行为',
      'IPv6 映射行为',
      'IPv4 过滤行为',
      'IPv6 过滤行为',
      'IPv4 NAT 类型',
      'IPv6 NAT 类型',
    };
    return const JsonEncoder.withIndent('  ').convert({
      'time': record.time.toUtc().toIso8601String(),
      'results': {
        for (final entry in record.values.entries)
          if (status.contains(entry.key) &&
              entry.value is String &&
              _knownStatus(entry.value as String))
            entry.key: entry.value,
      },
    });
  }

  static final _statusValues = {
    '已结束',
    '已中止',
    for (final status in [
      ...NatReachability.values,
      ...NatMappingBehavior.values,
      ...NatFilteringBehavior.values,
      ...NatLegacyType.values,
    ])
      ValueFormatters.formatEnum(status),
  };

  bool _knownStatus(String value) => _statusValues.contains(value);

  Future<void> _saveCsv(DiagnosticRecord record) async {
    final filename =
        'nat-report-${record.time.toUtc().microsecondsSinceEpoch}.csv';
    try {
      final csv = _csv(record);
      String message;
      if (Platform.isAndroid) {
        final saved = await const MethodChannel(
          'nat_tester/reports',
        ).invokeMethod<bool>('exportCsv', {'filename': filename, 'csv': csv});
        if (saved != true) return;
        message = '已导出 CSV。';
      } else {
        final documents = await getApplicationDocumentsDirectory();
        await documents.create(recursive: true);
        final file = await File(
          '${documents.path}/$filename',
        ).writeAsString(csv, flush: true);
        message = '已导出至 ${file.path}';
      }
      if (mounted) _toast(message);
    } catch (error) {
      if (mounted) _toast('导出失败：$error');
    }
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class ReportImportPage extends StatefulWidget {
  const ReportImportPage({super.key});

  @override
  State<ReportImportPage> createState() => _ReportImportPageState();
}

class _ReportImportPageState extends State<ReportImportPage> {
  final _source = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _source.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final count = await DiagnosticHistory.instance.import(_source.text);
      if (mounted) setState(() => _message = '已读取 $count 条报告。');
    } catch (error) {
      if (mounted) setState(() => _message = '导入失败：$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => DiagnosticLayout(
    children: [
      DiagnosticPanel(
        title: '导入报告 JSON',
        children: [
          TextField(controller: _source, minLines: 5, maxLines: 15),
          FilledButton(
            onPressed: _busy ? null : _import,
            child: const Text('导入报告'),
          ),
          if (_message != null) Text(_message!),
        ],
      ),
    ],
  );
}
