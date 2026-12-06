import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/reports/report_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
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
  AppLocalizations get l10n => AppLocalizations.of(context)!;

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
            DiagnosticError(
              snapshot.hasError ? l10n.reportReadFailed : l10n.reportMissing,
            ),
            TextButton(
              onPressed: () => context.go('/reports'),
              child: Text(l10n.backToHistory),
            ),
          ],
        );
      }
      final compact = WorkspaceViewport.usesBottomActions(context);
      final hasFindings = diagnosticFamilies(record.values).isNotEmpty;
      final summary = diagnosticSummary(record, l10n);
      final action = M3EButton.filled(
        onPressed: () => copyReportSummary(context, record),
        icon: const Icon(Icons.copy),
        label: Text(l10n.copyRedactedSummary),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: WorkspacePanes(
              primary: [
                WorkspaceHeader(
                  hasFindings
                      ? runHeadline(record, l10n)
                      : reportTitle(l10n, record.title),
                  description:
                      '${reportNetwork(l10n, record.network)} · ${_formatTime(context, record.time)}',
                ),
                if (hasFindings)
                  ReportFindings(record)
                else if (record.values.entries.any(
                  (field) =>
                      field.value != null &&
                      field.value is! List &&
                      field.value is! Map,
                ))
                  WorkspaceSection(
                    l10n.observations,
                    children: [
                      DiagnosticValues({
                        for (final field in record.values.entries)
                          if (field.value != null &&
                              field.value is! List &&
                              field.value is! Map)
                            reportField(l10n, field.key): switch (field.value) {
                              final String value => localizeDiagnosticText(
                                l10n,
                                reportStatus(l10n, value),
                              ),
                              final bool value => diagnosticBoolLabel(
                                l10n,
                                value,
                              ),
                              _ => field.value,
                            },
                      }),
                    ],
                  ),
                WorkspaceSection(
                  l10n.supportSummary,
                  children: [
                    if (hasFindings)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(l10n.previewRedactedText),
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
                  l10n.evidenceAndExport,
                  children: [
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(l10n.fullDiagnosticEvidence),
                      children: [
                        SelectableOutput(
                          const JsonEncoder.withIndent(
                            '  ',
                          ).convert(record.values),
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ],
                    ),
                    if (record.values['pcapFile'] case final String path)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(l10n.pcapFile),
                        children: [
                          SelectableOutput(path),
                          TextButton.icon(
                            onPressed: () => _copy(path),
                            icon: const Icon(Icons.copy),
                            label: Text(l10n.copyFileLocation),
                          ),
                        ],
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () => _copy(_history.encode([record])),
                          child: Text(l10n.copyJson),
                        ),
                        OutlinedButton(
                          onPressed: () => _exportJson(record),
                          child: Text(l10n.exportJson),
                        ),
                        OutlinedButton(
                          onPressed: () => _copy(_csv(record)),
                          child: Text(l10n.copyCsv),
                        ),
                        OutlinedButton(
                          onPressed: () => _saveCsv(record),
                          child: Text(l10n.exportCsv),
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
        if (saved && mounted) _toast(l10n.exportedJson);
      } else {
        final file = await _history.export([record]);
        if (mounted) _toast(l10n.reportExportedTo(file.path));
      }
    } catch (error) {
      if (mounted) _toast(l10n.reportExportFailed('$error'));
    }
  }

  Future<void> _copy(String data) async {
    await Clipboard.setData(ClipboardData(text: data));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.reportCopied)));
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
        message = l10n.exportedCsv;
      } else {
        final documents = await getApplicationDocumentsDirectory();
        await documents.create(recursive: true);
        final file = await File(
          '${documents.path}/$filename',
        ).writeAsString(csv, flush: true);
        message = l10n.reportExportedTo(file.path);
      }
      if (mounted) _toast(message);
    } catch (error) {
      if (mounted) _toast(l10n.reportExportFailed('$error'));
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
  AppLocalizations get l10n => AppLocalizations.of(context)!;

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
      if (mounted) setState(() => _message = l10n.reportsImported(count));
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = l10n.reportImportFailed(
            localizeDiagnosticText(l10n, error),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => DiagnosticLayout(
    children: [
      WorkspaceHeader(
        l10n.importDiagnostics,
        description: l10n.pasteReportJson,
      ),
      WorkspaceSection(
        l10n.reportContents,
        children: [
          TextField(
            controller: _source,
            minLines: 5,
            maxLines: 15,
            decoration: InputDecoration(labelText: l10n.reportJson),
          ),
          M3EButton.filled(
            onPressed: _busy ? null : _import,
            child: Text(l10n.importReport),
          ),
          if (_message != null) Text(_message!),
        ],
      ),
    ],
  );
}
