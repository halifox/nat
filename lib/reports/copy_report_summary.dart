import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/reports/diagnostic_summary.dart';

Future<void> copyReportSummary(
  BuildContext context,
  DiagnosticRecord record,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await Clipboard.setData(ClipboardData(text: diagnosticSummary(record)));
    if (messenger.mounted) {
      messenger.showSnackBar(const SnackBar(content: Text('已复制去地址摘要')));
    }
  } catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text('复制失败：$error')));
    }
  }
}
