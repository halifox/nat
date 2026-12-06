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
    final sections = <Widget>[];
    for (final group in widget.groups.entries) {
      if (_category != null && group.key != _category) continue;
      final links = group.value.where((link) {
        final text =
            '${group.key} ${link.title} ${_descriptions[link.path] ?? ''}';
        return text.toLowerCase().contains(_query);
      }).toList();
      if (links.isNotEmpty) {
        sections.add(_ToolSection(title: group.key, links: links));
      }
    }
    return DiagnosticLayout(
      children: [
        if (widget.adaptive) ...[
          const WorkspaceHeader('诊断工具', description: '按要解决的问题选择测试。'),
          TextField(
            decoration: const InputDecoration(
              labelText: '搜索工具',
              hintText: '例如 UDP、网关、DNS64',
              prefixIcon: Icon(Icons.search),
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
                for (final filter in [null, ...widget.groups.keys])
                  FilterChip(
                    label: Text(filter ?? '全部任务'),
                    selected: _category == filter,
                    onSelected: (selected) =>
                        setState(() => _category = selected ? filter : null),
                  ),
              ],
            ),
        ],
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
                subtitle: switch (_descriptions[link.path]) {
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

const _descriptions = {
  '/tools/stun': '观察服务器返回的 UDP 映射，也可切换传输方式',
  '/tools/stun/capabilities': '核对 RFC 5780 和备用端点能力',
  '/tools/sampling': '比较多个节点或连续观测映射变化',
  '/tools/udp-size': '寻找能够往返的报文大小',
  '/tools/nat': '分析映射、过滤和扩展能力',
  '/tools/nat/topology': '比较本机、网关与公网端点',
  '/tools/nat/port-allocation': '观察外部端口是否可预测',
  '/tools/nat/lifetime': '测量映射在无流量时的存活时间',
  '/tools/nat/hairpin': '探测本机能否经公网映射回访',
  '/tools/nat/port-mapping': '检查 PCP、NAT-PMP 和 UPnP IGD',
  '/tools/paths/dual-stack': '分别验证 IPv4、IPv6 及 DNS64／NAT64',
  '/network': '查看网络接口和本机地址',
  '/tools/turn': '检查分配与中继数据交换',
  '/tools/turn/transports': '对比 UDP、TCP、TLS 和 DTLS',
  '/tools/turn/lifecycle': '观察分配、权限和通道的生命周期',
  '/tools/turn/loopback': '用匹配的回包验证 UDP 中继',
  '/tools/protocol/inspect': '离线解码 Hex 或 Base64',
  '/tools/protocol/request': '构造、发送并检查 Binding 请求',
  '/tools/protocol/self-test': '在本机运行 UDP 回环自检',
};
