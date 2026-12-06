import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:duo_kit/duo_kit.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/server_catalog.dart';

class ServerPicker extends StatelessWidget {
  const ServerPicker({
    super.key,
    required this.kinds,
    required this.controller,
    this.enabled = true,
    this.onSelected,
  });

  final Set<NodeKind> kinds;
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onSelected;

  Future<void> _select(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;

    final loading = const ServerCatalog().load();
    final picked = await showDialog<ServerNode>(
      context: context,
      anchorPoint: FoldAnchor.controls.resolvePoint(context),
      builder: (dialog) => AlertDialog(
        title: Text(l10n.chooseFromServerDirectory),
        content: SizedBox(
          width: 440,
          child: FutureBuilder<List<ServerNode>>(
            future: loading,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(l10n.serverDirectoryUnavailable);
              }
              if (!snapshot.hasData) {
                return WorkspaceProgress(label: l10n.working);
              }
              final nodes =
                  snapshot.data!
                      .where((node) => kinds.contains(node.kind))
                      .toList()
                    ..sort(
                      (a, b) => a.favorite == b.favorite
                          ? a.name.compareTo(b.name)
                          : a.favorite
                          ? -1
                          : 1,
                    );
              if (nodes.isEmpty) return Text(l10n.noApplicableServers);
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final node in nodes)
                      ListTile(
                        title: Text(node.name),
                        subtitle: Text(node.address),
                        onTap: () => Navigator.pop(dialog, node),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialog);
              if (context.mounted) context.push('/settings/servers');
            },
            child: Text(l10n.manageServerDirectory),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
    if (picked != null && context.mounted && enabled) {
      final onSelected = this.onSelected;
      if (onSelected == null) {
        controller.text = picked.address;
      } else {
        onSelected(picked.address);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      tooltip: l10n.chooseFromServerDirectory,
      icon: const Icon(Icons.dns_outlined),
      onPressed: enabled ? () => _select(context) : null,
    );
  }
}
