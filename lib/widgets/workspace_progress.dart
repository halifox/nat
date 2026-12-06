import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EProgressIndicator;
import 'package:material_ui/material_ui.dart';

class WorkspaceProgress extends StatelessWidget {
  const WorkspaceProgress({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Semantics(
        liveRegion: true,
        child: Text(label, style: Theme.of(context).textTheme.labelLarge),
      );
    }
    return M3EProgressIndicator.linearWavy(semanticsLabel: label);
  }
}
