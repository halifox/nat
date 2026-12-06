import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/reports/diagnostic_summary.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

Future<void> copyReportSummary(
  BuildContext context,
  DiagnosticRecord record,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final compact = WorkspaceViewport.usesBottomActions(context);
  String message;
  try {
    await Clipboard.setData(ClipboardData(text: diagnosticSummary(record)));
    message = '已复制去地址摘要';
  } catch (error) {
    message = '复制失败：$error';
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
