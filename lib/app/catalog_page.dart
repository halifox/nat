import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class CatalogPage extends StatelessWidget {
  const CatalogPage({super.key, required this.groups, this.adaptive = false});

  final Map<String, List<ToolLink>> groups;
  final bool adaptive;

  @override
  Widget build(BuildContext context) {
    final panels = [
      for (final group in groups.entries)
        DiagnosticPanel(
          title: group.key,
          children: [
            for (final link in group.value)
              ListTile(
                leading: Icon(link.icon),
                title: Text(link.title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(link.path),
              ),
          ],
        ),
    ];
    return DiagnosticLayout(
      children: adaptive
          ? [
              for (var i = 0; i < panels.length; i += 2)
                DiagnosticColumns(children: panels.skip(i).take(2).toList()),
            ]
          : panels,
    );
  }
}
