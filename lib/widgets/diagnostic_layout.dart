import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';

class DiagnosticLayout extends StatelessWidget {
  const DiagnosticLayout({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = constraints.maxWidth >= 800 ? 28.0 : 16.0;
        return ListView(
          padding: EdgeInsets.all(padding),
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final child in children)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: child,
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class DiagnosticPanel extends StatelessWidget {
  const DiagnosticPanel({
    required this.title,
    required this.children,
    super.key,
  });
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            for (final child in children)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: child),
          ],
        ),
      ),
    );
  }
}

class DiagnosticColumns extends StatelessWidget {
  const DiagnosticColumns({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 700 && children.length > 1
            ? 2
            : 1;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final child in children)
              SizedBox(
                width: (constraints.maxWidth - 16 * (columns - 1)) / columns,
                child: child,
              ),
          ],
        );
      },
    );
  }
}

class DiagnosticValues extends StatelessWidget {
  const DiagnosticValues(this.values, {super.key});
  final Map<String, Object?> values;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in values.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${entry.key}  ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: '${entry.value ?? '—'}'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// Dynamic SelectableText can trigger startEditing on a read-only macOS
// accessibility node in Flutter 3.50 (flutter/flutter#196761).
class SelectableOutput extends StatelessWidget {
  const SelectableOutput(this.contents, {super.key, this.style, this.maxLines});

  final String contents;
  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: Text(contents, style: style, maxLines: maxLines),
  );
}

class DiagnosticError extends StatelessWidget {
  const DiagnosticError(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => SelectableOutput(
    message,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );
}

Future<void> saveDiagnostic(
  BuildContext context,
  String title,
  Map<String, Object?> values,
) async {
  var label = '';
  final selected = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('保存诊断结果'),
      content: TextField(
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(
          labelText: '网络或场景名称',
          hintText: '例如 家中 Wi‑Fi',
        ),
        onChanged: (value) => label = value.trim(),
        onSubmitted: (_) => Navigator.pop(context, label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, label),
          child: const Text('保存'),
        ),
      ],
    ),
  );
  if (selected == null || !context.mounted) return;
  try {
    await DiagnosticHistory.instance.add(
      DiagnosticRecord(
        title,
        selected.isEmpty ? '未命名网络' : selected,
        DateTime.now(),
        values,
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已保存到历史与报告')));
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('保存失败：$error')));
    }
  }
}
