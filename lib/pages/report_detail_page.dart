import 'dart:convert';
import 'dart:io';

import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:nat_tester/reports/diagnostic_summary.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/reports/copy_report_summary.dart';
import 'package:nat_tester/reports/diagnostic_findings.dart';
import 'package:nat_tester/reports/report_findings.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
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
              onPressed: () => context.go('/reports'),
              child: const Text('返回历史'),
            ),
          ],
        );
      }
      final compact = WorkspaceViewport.usesBottomActions(context);
      final hasFindings = diagnosticFamilies(record.values).isNotEmpty;
      final summary = diagnosticSummary(record);
      final action = M3EButton.filled(
        onPressed: () => copyReportSummary(context, record),
        icon: const Icon(Icons.copy),
        label: const Text('复制去地址摘要'),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: WorkspacePanes(
              primary: [
                WorkspaceHeader(
                  hasFindings ? runHeadline(record) : record.title,
                  description:
                      '${record.network} · ${_formatTime(context, record.time)}',
                ),
                if (hasFindings) ReportFindings(record),
                WorkspaceSection(
                  '工单摘要',
                  children: [
                    if (hasFindings)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('预览去地址文本'),
                        children: [SelectableOutput(summary)],
                      )
                    else
                      SelectableOutput(summary),
                    if (!compact)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: action,
                      ),
                  ],
                ),
              ],
              supporting: [
                WorkspaceSection(
                  '证据与导出',
                  children: [
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('完整诊断证据'),
                      children: [
                        SelectableOutput(
                          const JsonEncoder.withIndent(
                            '  ',
                          ).convert(record.values),
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                    if (record.values['PCAP 文件'] case final String path)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('PCAP 文件'),
                        children: [
                          SelectableOutput(path),
                          TextButton.icon(
                            onPressed: () => _copy(path),
                            icon: const Icon(Icons.copy),
                            label: const Text('复制文件位置'),
                          ),
                        ],
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () => _copy(_history.encode([record])),
                          child: const Text('复制 JSON'),
                        ),
                        OutlinedButton(
                          onPressed: () => _exportJson(record),
                          child: const Text('导出 JSON'),
                        ),
                        OutlinedButton(
                          onPressed: () => _copy(_csv(record)),
                          child: const Text('复制 CSV'),
                        ),
                        OutlinedButton(
                          onPressed: () => _saveCsv(record),
                          child: const Text('导出 CSV'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (compact) WorkspaceActions(children: [action]),
        ],
      );
    },
  );

  Future<void> _exportJson(DiagnosticRecord record) async {
    try {
      if (Platform.isAndroid) {
        final saved = await DiagnosticHistory.exportToAndroidDocuments(
          _history.encode([record]),
        );
        if (saved && mounted) _toast('已导出 JSON');
      } else {
        final file = await _history.export([record]);
        if (mounted) _toast('已导出至 ${file.path}');
      }
    } catch (error) {
      if (mounted) _toast('导出失败：$error');
    }
  }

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

String _formatTime(BuildContext context, DateTime value) {
  final local = value.toLocal();
  final date = MaterialLocalizations.of(context).formatMediumDate(local);
  return '$date · ${TimeOfDay.fromDateTime(local).format(context)}';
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
      const WorkspaceHeader(
        '导入既有诊断',
        description: '粘贴 NAT Toolbox 导出的 JSON 内容。',
      ),
      WorkspaceSection(
        '报告内容',
        children: [
          TextField(
            controller: _source,
            minLines: 5,
            maxLines: 15,
            decoration: const InputDecoration(labelText: '报告 JSON'),
          ),
          M3EButton.filled(
            onPressed: _busy ? null : _import,
            child: const Text('导入报告'),
          ),
          if (_message != null) Text(_message!),
        ],
      ),
    ],
  );
}
