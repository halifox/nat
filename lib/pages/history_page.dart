import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/reports/report_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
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
    final l10n = AppLocalizations.of(context)!;
    final history = DiagnosticHistory.instance;
    final load = useMemoized(history.load);
    final loaded = useFuture(load);
    useListenable(history);
    final selected = useState<Set<DiagnosticRecord>>({});
    final exporting = useState(false);
    final filter = useState('');
    final records = history.records.where((record) {
      final query = filter.value.trim().toLowerCase();
      return '${reportNetwork(l10n, record.network)} ${reportTitle(l10n, record.title)}'
          .toLowerCase()
          .contains(query);
    }).toList();
    final compare = history.records.where(selected.value.contains).toList();

    final compact = WorkspaceViewport.usesBottomActions(context);
    final actions = <Widget>[
      OutlinedButton.icon(
        onPressed: () => context.push('/reports/import'),
        icon: const Icon(Icons.upload_file_outlined),
        label: Text(l10n.importReport),
      ),
      if (compare.isEmpty) Text(l10n.reportSelectionHelp),
      if (compare.isNotEmpty)
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (compare.length == 2)
              M3EButton.filled(
                icon: const Icon(Icons.compare_arrows),
                label: Text(l10n.compareSelectedReports),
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
              label: Text(l10n.copyJson),
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: history.encode(compare)),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.copiedReportJson)),
                  );
                }
              },
            ),
            M3EButton.outlined(
              icon: const Icon(Icons.download_outlined),
              label: Text(l10n.exportJsonFile),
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
                              SnackBar(content: Text(l10n.exportedReport)),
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
                              title: Text(l10n.exportedReport),
                              content: SelectableOutput(file.path),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: Text(l10n.close),
                                ),
                              ],
                            ),
                          );
                        }
                      } catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(l10n.reportExportFailed('$error')),
                            ),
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
        WorkspaceHeader(
          l10n.diagnosticHistory,
          description: l10n.diagnosticHistoryDetail,
        ),
        if (loaded.hasError)
          DiagnosticError(l10n.reportHistoryReadFailed('${loaded.error}')),
        if (loaded.connectionState != ConnectionState.done)
          WorkspaceProgress(label: l10n.working),
        TextField(
          onChanged: (value) => filter.value = value,
          decoration: InputDecoration(
            labelText: l10n.searchToolOrNetwork,
            prefixIcon: const Icon(Icons.search),
          ),
        ),
        if (compact && compare.isEmpty) ...actions,
        if (records.isEmpty &&
            loaded.connectionState == ConnectionState.done &&
            !loaded.hasError)
          Text(
            filter.value.trim().isEmpty
                ? l10n.emptyReports
                : l10n.noMatchingReports,
          ),
        for (final record in records)
          Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Checkbox(
                  semanticLabel: l10n.selectNamedReport(
                    '${reportNetwork(l10n, record.network)} · ${reportTitle(l10n, record.title)}',
                  ),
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
                title: Text(
                  '${reportNetwork(l10n, record.network)} · ${reportTitle(l10n, record.title)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/reports/${record.id}'),
                subtitle: Text(_reportTime(context, record.time)),
              ),
              const Divider(height: 1),
            ],
          ),
      ],
      supporting: [
        if (!compact) WorkspaceSection(l10n.reportActions, children: actions),
      ],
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
    final l10n = AppLocalizations.of(context)!;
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
          DiagnosticError(l10n.selectTwoReports),
          TextButton(
            onPressed: () => context.go('/reports'),
            child: Text(l10n.backToReports),
          ),
        ],
      );
    }
    final (older, newer) = a.time.isAfter(b.time) ? (b, a) : (a, b);
    final left = _comparisonValues(older.values);
    final right = _comparisonValues(newer.values);
    final conditions = {
      'server': l10n.servers,
      'behaviorServer': l10n.natBehaviorServer,
      'addressFamily': l10n.addressFamily,
      'transport': l10n.transport,
    };
    final changes = {
      for (final name in {...left.keys, ...right.keys})
        if (!conditions.containsKey(name) && left[name] != right[name])
          reportField(
            l10n,
            name,
          ): '${_comparisonLabel(l10n, left[name])} → ${_comparisonLabel(l10n, right[name])}',
    };
    final comparisons = {
      l10n.comparisonTool: (
        reportTitle(l10n, older.title),
        reportTitle(l10n, newer.title),
      ),
      l10n.networkNote: (
        reportNetwork(l10n, older.network),
        reportNetwork(l10n, newer.network),
      ),
      for (final key in conditions.keys)
        if (left.containsKey(key) || right.containsKey(key))
          conditions[key]!: (
            _comparisonLabel(l10n, left[key]),
            _comparisonLabel(l10n, right[key]),
          ),
    };
    return WorkspacePanes(
      primary: [
        WorkspaceHeader(
          l10n.earlierToLater,
          description:
              '${_reportTime(context, older.time)} → ${_reportTime(context, newer.time)}',
        ),
        WorkspaceSection(
          l10n.changes,
          children: [
            if (changes.isEmpty)
              Text(l10n.comparisonFieldsMatch)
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
          l10n.testConditions,
          children: [
            for (final entry in comparisons.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.key),
                subtitle: Text(
                  entry.value.$1 == entry.value.$2
                      ? l10n.sameValue(entry.value.$1)
                      : '${entry.value.$1} → ${entry.value.$2}',
                ),
              ),
            const Divider(),
            for (final (label, record) in [
              (l10n.openEarlierReport, older),
              (l10n.openLaterReport, newer),
            ])
              OutlinedButton(
                onPressed: () => context.push('/reports/${record.id}'),
                child: Text(label),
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
      if (entry.value case {'summary': final Map summary})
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

String _comparisonLabel(AppLocalizations l10n, Object? value) =>
    switch (value) {
      null => l10n.notRecorded,
      final bool value => diagnosticBoolLabel(l10n, value),
      final String value => localizeDiagnosticText(
        l10n,
        reportStatus(l10n, value),
      ),
      _ => value.toString(),
    };
