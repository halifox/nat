import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:duo_kit/duo_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';

/// The width left for routed pages after navigation and safe areas.
class WorkspaceViewport extends InheritedWidget {
  const WorkspaceViewport({
    super.key,
    required this.width,
    required super.child,
  });

  final double width;

  static const twoPaneWidth = 656.0;

  /// A bottom action spans the page only when its content uses one column.
  static bool usesBottomActions(BuildContext context) {
    final geometry = FoldGeometry.of(context);
    final viewport = context
        .dependOnInheritedWidgetOfExactType<WorkspaceViewport>();
    final availableWidth = viewport?.width ?? geometry.availableWidth;
    return geometry.division == null && availableWidth < twoPaneWidth;
  }

  @override
  bool updateShouldNotify(WorkspaceViewport oldWidget) =>
      width != oldWidget.width;
}

/// Keeps panes mounted as the page moves between stacked, wide and folded layouts.
class WorkspacePanes extends StatelessWidget {
  const WorkspacePanes({
    super.key,
    required this.primary,
    required this.supporting,
    this.emptySupporting,
  });

  final List<Widget> primary;
  final List<Widget> supporting;
  final String? emptySupporting;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: FoldSplitView(
      first: _Pane(children: primary),
      second: _Pane(
        children: [
          if (emptySupporting case final message? when supporting.isEmpty)
            WorkspaceSection(
              (AppLocalizations.of(context)!).resultsAndEvidence,
              children: [
                Text(
                  message,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ...supporting,
        ],
      ),
      unfoldedBuilder: (context, first, second) => LayoutBuilder(
        builder: (context, constraints) {
          const gap = 24.0;
          final wide =
              constraints.maxWidth >= WorkspaceViewport.twoPaneWidth &&
              (supporting.isNotEmpty || emptySupporting != null);
          return DiagnosticLayout(
            avoidFold: false,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: gap,
                  children: [
                    Expanded(flex: 7, child: first),
                    Expanded(flex: 4, child: second),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 20,
                  children: [first, second],
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _Pane extends StatelessWidget {
  const _Pane({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final split = constraints.hasBoundedHeight;
      return SingleChildScrollView(
        primary: false,
        padding: split ? const EdgeInsets.all(16) : EdgeInsets.zero,
        physics: split ? null : const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: children,
        ),
      );
    },
  );
}
