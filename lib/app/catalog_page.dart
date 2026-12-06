import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, required this.groups, this.adaptive = false});

  final Map<String, List<ToolLink>> groups;
  final bool adaptive;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[];
    for (final group in widget.groups.entries) {
      final links = group.value
          .where(
            (link) =>
                group.key.toLowerCase().contains(_query) ||
                link.title.toLowerCase().contains(_query),
          )
          .toList();
      if (links.isNotEmpty) {
        sections.add(_ToolSection(title: group.key, links: links));
      }
    }
    return DiagnosticLayout(
      children: [
        if (widget.adaptive)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: TextField(
                decoration: const InputDecoration(
                  labelText: '搜索工具',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
            ),
          ),
        if (sections.isEmpty) const Text('找不到匹配的工具。'),
        if (widget.adaptive)
          for (var i = 0; i < sections.length; i += 2)
            DiagnosticColumns(children: sections.skip(i).take(2).toList())
        else
          ...sections,
      ],
    );
  }
}

class _ToolSection extends StatelessWidget {
  const _ToolSection({required this.title, required this.links});
  final String title;
  final List<ToolLink> links;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 8),
          child: Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final (index, link) in links.indexed)
          Material(
            color: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(index == 0 ? 24 : 4),
                bottom: Radius.circular(index == links.length - 1 ? 24 : 4),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: colors.secondaryContainer,
                foregroundColor: colors.onSecondaryContainer,
                child: Icon(link.icon, size: 20),
              ),
              title: Text(link.title),
              trailing: const Icon(Icons.arrow_forward_rounded),
              onTap: () => context.go(link.path),
            ),
          ),
      ],
    );
  }
}
