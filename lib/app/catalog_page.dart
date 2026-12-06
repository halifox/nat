import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key, required this.groups, this.adaptive = false});

  final Map<String, List<ToolLink>> groups;
  final bool adaptive;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  var _query = '';
  String? _category;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final sections = <Widget>[];
    for (final group in widget.groups.entries) {
      if (_category != null && group.value.firstOrNull?.path != _category) {
        continue;
      }
      final links = group.value.where((link) {
        final text =
            '${group.key} ${link.title} ${_description(l10n, link.path) ?? ''}';
        return text.toLowerCase().contains(_query);
      }).toList();
      if (links.isNotEmpty) {
        sections.add(_ToolSection(title: group.key, links: links));
      }
    }
    return DiagnosticLayout(
      children: [
        if (widget.adaptive) ...[
          WorkspaceHeader(
            l10n.diagnosticTools,
            description: l10n.diagnosticToolsHelp,
          ),
          TextField(
            decoration: InputDecoration(
              labelText: l10n.searchTools,
              hintText: l10n.searchToolsHint,
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: (value) => setState(() {
              _query = value.trim().toLowerCase();
              if (_query.isNotEmpty) _category = null;
            }),
          ),
          if (_query.isEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final filter in [null, ...widget.groups.entries])
                  FilterChip(
                    label: Text(filter?.key ?? l10n.allTasks),
                    selected: _category == filter?.value.firstOrNull?.path,
                    onSelected: (selected) => setState(
                      () => _category = selected
                          ? filter?.value.firstOrNull?.path
                          : null,
                    ),
                  ),
              ],
            ),
        ],
        if (sections.isEmpty) Text(l10n.noMatchingTools),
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
    final l10n = AppLocalizations.of(context)!;

    final colors = Theme.of(context).colorScheme;
    return WorkspaceSection(
      title,
      children: [
        for (final link in links)
          Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(link.icon, color: colors.primary),
                title: Text(link.title),
                subtitle: switch (_description(l10n, link.path)) {
                  final String description => Text(description),
                  null => null,
                },
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(link.path),
              ),
              const Divider(height: 1),
            ],
          ),
      ],
    );
  }
}

String? _description(AppLocalizations l10n, String path) => switch (path) {
  '/tools/stun' => l10n.stunCatalogDetail,
  '/tools/stun/capabilities' => l10n.stunCapabilitiesCatalogDetail,
  '/tools/sampling' => l10n.samplingCatalogDetail,
  '/tools/udp-size' => l10n.udpSizeCatalogDetail,
  '/tools/nat' => l10n.natCatalogDetail,
  '/tools/nat/topology' => l10n.topologyCatalogDetail,
  '/tools/nat/port-allocation' => l10n.portAllocationCatalogDetail,
  '/tools/nat/lifetime' => l10n.lifetimeCatalogDetail,
  '/tools/nat/hairpin' => l10n.hairpinCatalogDetail,
  '/tools/nat/port-mapping' => l10n.gatewayCatalogDetail,
  '/tools/paths/dual-stack' => l10n.dualStackCatalogDetail,
  '/network' => l10n.interfacesCatalogDetail,
  '/tools/turn' => l10n.turnCatalogDetail,
  '/tools/turn/transports' => l10n.turnMatrixCatalogDetail,
  '/tools/turn/lifecycle' => l10n.turnLifecycleCatalogDetail,
  '/tools/turn/loopback' => l10n.turnLoopbackCatalogDetail,
  '/tools/protocol/inspect' => l10n.inspectCatalogDetail,
  '/tools/protocol/request' => l10n.requestCatalogDetail,
  '/tools/protocol/self-test' => l10n.selfTestCatalogDetail,
  _ => null,
};
