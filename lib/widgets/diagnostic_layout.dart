import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:duo_kit/duo_kit.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';

class DiagnosticLayout extends StatelessWidget {
  const DiagnosticLayout({
    required this.children,
    this.avoidFold = true,
    super.key,
  });
  final List<Widget> children;
  final bool avoidFold;

  @override
  Widget build(BuildContext context) {
    final content = Material(
      color: Theme.of(context).colorScheme.surface,
      child: LayoutBuilder(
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
      ),
    );
    return avoidFold
        ? FoldSplitView(
            first: content,
            second: const SizedBox.expand(),
            unfoldedBuilder: (context, first, second) => first,
          )
        : content;
  }
}

class DiagnosticPanel extends StatelessWidget {
  const DiagnosticPanel({
    required this.title,
    required this.children,
    this.prominent = false,
    super.key,
  });
  final String title;
  final List<Widget> children;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: prominent ? palette.primaryContainer : null,
        borderRadius: prominent ? BorderRadius.circular(20) : null,
        border: prominent
            ? null
            : Border(top: BorderSide(color: palette.outlineVariant)),
      ),
      child: Padding(
        padding: prominent
            ? const EdgeInsets.all(20)
            : const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: prominent ? palette.onPrimaryContainer : null,
                ),
              ),
            ),
            ...children,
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
    localizeDiagnosticText(AppLocalizations.of(context)!, message),
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );
}

Future<void> saveDiagnostic(
  BuildContext context,
  String title,
  Map<String, Object?> values,
) async {
  final l10n = AppLocalizations.of(context)!;
  var label = '';
  final selected = await showDialog<String>(
    context: context,
    anchorPoint: FoldAnchor.controls.resolvePoint(context),
    builder: (context) => AlertDialog(
      title: Text(l10n.saveDiagnosticResult),
      content: TextField(
        autofocus: true,
        maxLength: 60,
        decoration: InputDecoration(
          labelText: l10n.networkOrScenario,
          hintText: l10n.networkNameExample,
        ),
        onChanged: (value) => label = value.trim(),
        onSubmitted: (_) => Navigator.pop(context, label),
      ),
      actions: [
        M3EButton.text(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        M3EButton.filled(
          onPressed: () => Navigator.pop(context, label),
          child: Text(l10n.save),
        ),
      ],
    ),
  );
  if (selected == null || !context.mounted) return;
  try {
    await DiagnosticHistory.instance.add(
      DiagnosticRecord(title, selected, DateTime.now(), values),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.savedToHistoryAndReports)));
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.settingsSaveError('$error'))));
    }
  }
}
