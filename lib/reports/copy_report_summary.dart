import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/reports/diagnostic_summary.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

Future<void> copyReportSummary(
  BuildContext context,
  DiagnosticRecord record,
) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final compact = WorkspaceViewport.usesBottomActions(context);
  String message;
  try {
    await Clipboard.setData(
      ClipboardData(text: diagnosticSummary(record, l10n)),
    );
    message = l10n.redactedSummaryCopied;
  } catch (error) {
    message = l10n.copyReportFailed(localizeDiagnosticText(l10n, error));
  }
  if (!messenger.mounted) return;

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin: compact ? const EdgeInsets.fromLTRB(16, 0, 16, 76) : null,
        width: compact ? null : 420,
      ),
    );
}
