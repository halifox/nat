import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';

/// Keeps both panes mounted while changing display width.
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
  Widget build(BuildContext context) => DiagnosticLayout(
    children: [
      LayoutBuilder(
        builder: (context, constraints) {
          const gap = 24.0;
          final width = constraints.maxWidth;
          final wide =
              width >= 790 &&
              (supporting.isNotEmpty || emptySupporting != null);
          final primaryWidth = wide ? (width - gap) * 7 / 11 : width;
          return Wrap(
            spacing: gap,
            runSpacing: 20,
            children: [
              SizedBox(
                width: primaryWidth,
                child: _Pane(children: primary),
              ),
              SizedBox(
                width: wide ? width - gap - primaryWidth : width,
                child: _Pane(
                  children: [
                    if (emptySupporting case final String message
                        when supporting.isEmpty)
                      WorkspaceSection(
                        '结果与证据',
                        children: [
                          Text(
                            message,
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ...supporting,
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

class _Pane extends StatelessWidget {
  const _Pane({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: children,
  );
}
