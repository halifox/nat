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
    final loading = const ServerCatalog().load();
    final picked = await showDialog<ServerNode>(
      context: context,
      anchorPoint: FoldAnchor.controls.resolvePoint(context),
      builder: (dialog) => AlertDialog(
        title: const Text('从服务器目录选择'),
        content: SizedBox(
          width: 440,
          child: FutureBuilder<List<ServerNode>>(
            future: loading,
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Text('无法读取服务器目录。');
              if (!snapshot.hasData) {
                return const WorkspaceProgress(label: '正在处理');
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
              if (nodes.isEmpty) return const Text('目录中没有适用于此任务的节点。');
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
            child: const Text('管理目录'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('取消'),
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
  Widget build(BuildContext context) => IconButton(
    tooltip: '从服务器目录选择',
    icon: const Icon(Icons.dns_outlined),
    onPressed: enabled ? () => _select(context) : null,
  );
}
