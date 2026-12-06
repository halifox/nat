import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class CatalogPage extends StatelessWidget {
  const CatalogPage({super.key, required this.groups});

  final Map<String, List<ToolLink>> groups;

  @override
  Widget build(BuildContext context) => DiagnosticLayout(
    children: [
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
    ],
  );
}
