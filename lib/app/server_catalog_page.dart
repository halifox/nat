import 'dart:convert';

import 'package:duo_kit/duo_kit.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

export 'server_catalog.dart' show NodeKind, ServerNode;

class ServerCatalogPage extends StatefulWidget {
  const ServerCatalogPage({super.key});

  @override
  State<ServerCatalogPage> createState() => _ServerCatalogPageState();
}

class _ServerCatalogPageState extends State<ServerCatalogPage> {
  late final Future<void> _loading = _load();
  List<ServerNode> _nodes = [];
  bool _writing = false;
  String _filter = '';

  final _catalog = const ServerCatalog();

  Future<void> _load() async => _nodes = await _catalog.load();

  Future<void> _save(List<ServerNode> nodes) async {
    if (_writing) return;
    setState(() => _writing = true);
    try {
      await _catalog.save(nodes);
      if (mounted) setState(() => _nodes = nodes);
    } catch (error) {
      if (mounted) _notice('无法保存节点：$error');
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  void _notice(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _edit([int? index]) async {
    final node = await showDialog<ServerNode>(
      context: context,
      anchorPoint: FoldAnchor.controls.resolvePoint(context),
      builder: (_) => _NodeEditor(node: index == null ? null : _nodes[index]),
    );
    if (node == null || !mounted) return;
    final nodes = [..._nodes];
    if (index == null) {
      nodes.add(node);
    } else {
      nodes[index] = node;
    }
    await _save(nodes);
  }

  Future<void> _import() async {
    try {
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (text == null || !mounted) return;
      final records = _catalog.decode(text);
      final nodes = {
        for (final node in [..._nodes, ...records])
          (node.kind, node.address): node,
      };
      await _save(nodes.values.toList());
    } catch (_) {
      if (mounted) _notice('剪贴板中的节点 JSON 无效。');
    }
  }

  List<int> get _visibleIndexes =>
      [
        for (final (index, node) in _nodes.indexed)
          if ('${node.name} ${node.address} ${node.tags.join(' ')}'
              .toLowerCase()
              .contains(_filter))
            index,
      ]..sort(
        (a, b) => (_nodes[b].favorite ? 1 : 0) - (_nodes[a].favorite ? 1 : 0),
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loading,
    builder: (context, snapshot) {
      final ready =
          snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError;
      return DiagnosticLayout(
        children: [
          if (snapshot.hasError) DiagnosticError('无法打开服务器目录：${snapshot.error}'),
          if (snapshot.connectionState != ConnectionState.done)
            const WorkspaceProgress(label: '正在处理'),
          if (ready)
            DiagnosticPanel(
              title: '服务器目录',
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    M3EButton.filled(
                      onPressed: _writing ? null : _edit,
                      icon: const Icon(Icons.add),
                      label: const Text('添加节点'),
                    ),
                    M3EButton.outlined(
                      onPressed: _writing ? null : _import,
                      child: const Text('导入节点 JSON'),
                    ),
                    M3EButton.outlined(
                      onPressed: _nodes.isEmpty
                          ? null
                          : () async {
                              await Clipboard.setData(
                                ClipboardData(
                                  text: jsonEncode(
                                    _nodes
                                        .map((node) => node.toJson())
                                        .toList(),
                                  ),
                                ),
                              );
                              if (mounted) _notice('已复制节点 JSON。');
                            },
                      child: const Text('复制节点 JSON'),
                    ),
                  ],
                ),
                TextField(
                  decoration: const InputDecoration(labelText: '搜索名称、地址或标签'),
                  onChanged: (value) =>
                      setState(() => _filter = value.trim().toLowerCase()),
                ),
                if (_nodes.isEmpty) const Text('暂无节点。添加服务器后可复制地址到对应工具。'),
                for (final index in _visibleIndexes)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: IconButton(
                      tooltip: '切换收藏',
                      icon: Icon(
                        _nodes[index].favorite ? Icons.star : Icons.star_border,
                      ),
                      onPressed: _writing
                          ? null
                          : () {
                              final node = _nodes[index];
                              final nodes = [..._nodes];
                              nodes[index] = ServerNode(
                                name: node.name,
                                address: node.address,
                                kind: node.kind,
                                favorite: !node.favorite,
                                tags: node.tags,
                              );
                              _save(nodes);
                            },
                    ),
                    title: Text(_nodes[index].name),
                    subtitle: Text(
                      '${_nodes[index].kind.label} · ${_nodes[index].address}${_nodes[index].tags.isEmpty ? '' : ' · ${_nodes[index].tags.join('、')}'}',
                    ),
                    onTap: _writing ? null : () => _edit(index),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) async {
                        if (action == 'use') {
                          final node = _nodes[index];
                          final path = switch (node.kind) {
                            NodeKind.stun => '/tools/stun',
                            NodeKind.behavior => '/tools/nat',
                            NodeKind.turn => '/tools/turn',
                            NodeKind.signaling => '/sessions/new',
                          };
                          context.go(
                            Uri(
                              path: path,
                              queryParameters: {'server': node.address},
                            ).toString(),
                          );
                        } else if (action == 'copy') {
                          await Clipboard.setData(
                            ClipboardData(text: _nodes[index].address),
                          );
                          if (mounted) _notice('已复制服务器地址。');
                        } else {
                          final nodes = [..._nodes]..removeAt(index);
                          await _save(nodes);
                        }
                      },
                      enabled: !_writing,
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'use', child: Text('在诊断工具中打开')),
                        PopupMenuItem(value: 'copy', child: Text('复制地址')),
                        PopupMenuItem(value: 'remove', child: Text('移除节点')),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

class _NodeEditor extends StatefulWidget {
  const _NodeEditor({this.node});
  final ServerNode? node;

  @override
  State<_NodeEditor> createState() => _NodeEditorState();
}

class _NodeEditorState extends State<_NodeEditor> {
  late final _name = TextEditingController(text: widget.node?.name);
  late final _address = TextEditingController(text: widget.node?.address);
  late final _tags = TextEditingController(text: widget.node?.tags.join(', '));
  late var _kind = widget.node?.kind ?? NodeKind.stun;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _tags.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      final node = ServerNode.fromJson({
        'name': _name.text,
        'address': _address.text,
        'kind': _kind.name,
        'favorite': widget.node?.favorite ?? false,
        'tags': _tags.text.split(RegExp('[,，]')),
      });
      Navigator.pop(context, node);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.node == null ? '添加节点' : '编辑节点'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<NodeKind>(
          isExpanded: true,
          initialValue: _kind,
          decoration: const InputDecoration(labelText: '服务类型'),
          items: [
            for (final kind in NodeKind.values)
              DropdownMenuItem(value: kind, child: Text(kind.label)),
          ],
          onChanged: (kind) {
            if (kind != null) setState(() => _kind = kind);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: '名称'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _address,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(labelText: '服务器 URI', errorText: _error),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _tags,
          decoration: const InputDecoration(labelText: '标签（逗号分隔）'),
        ),
      ],
    ),
    actions: [
      M3EButton.text(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      M3EButton.filled(onPressed: _submit, child: const Text('保存')),
    ],
  );
}
