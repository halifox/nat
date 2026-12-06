import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

enum NodeKind {
  stun('STUN'),
  behavior('NAT 行为发现'),
  turn('TURN'),
  signaling('配对与主动探测');

  const NodeKind(this.label);
  final String label;
}

class ServerNode {
  const ServerNode({
    required this.name,
    required this.address,
    required this.kind,
    this.favorite = false,
    this.tags = const [],
  });

  factory ServerNode.fromJson(Map<String, dynamic> json) {
    final node = ServerNode(
      name: (json['name'] as String).trim(),
      address: (json['address'] as String).trim(),
      kind: NodeKind.values.byName(json['kind'] as String),
      favorite: json['favorite'] == true,
      tags: (json['tags'] as List? ?? const [])
          .map((tag) => (tag as String).trim())
          .where((tag) => tag.isNotEmpty)
          .toSet()
          .take(12)
          .toList(),
    );
    final uri = Uri.tryParse(node.address);
    final schemes = switch (node.kind) {
      NodeKind.stun || NodeKind.behavior => {'stun', 'stuns'},
      NodeKind.turn => {'turn', 'turns'},
      NodeKind.signaling => {'https'},
    };
    if (node.name.isEmpty ||
        uri == null ||
        !schemes.contains(uri.scheme) ||
        node.address.substring(uri.scheme.length + 1).trim().isEmpty ||
        uri.userInfo.isNotEmpty ||
        node.address.contains('@')) {
      throw const FormatException('请填写有效的名称和地址，地址中不能包含凭据。');
    }
    return node;
  }

  final String name;
  final String address;
  final NodeKind kind;
  final bool favorite;
  final List<String> tags;

  Map<String, Object> toJson() => {
    'name': name,
    'address': address,
    'kind': kind.name,
    'favorite': favorite,
    'tags': tags,
  };
}

class ServerCatalog {
  const ServerCatalog();

  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/nodes.json');
  }

  List<ServerNode> decode(String text) => [
    for (final item in jsonDecode(text) as List)
      ServerNode.fromJson(Map<String, dynamic>.from(item as Map)),
  ];

  Future<List<ServerNode>> load() async {
    final file = await _file();
    return await file.exists() ? decode(await file.readAsString()) : [];
  }

  Future<void> save(List<ServerNode> nodes) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode(nodes.map((node) => node.toJson()).toList()),
      flush: true,
    );
    await temporary.rename(file.path);
  }
}
