import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

class SessionHub extends StatelessWidget {
  const SessionHub({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return WorkspacePanes(
      primary: [
        const WorkspaceHeader('双端联测', description: '交换实际测试数据，确认两个设备之间的路径。'),
        Material(
          color: colors.primaryContainer,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
            bottomLeft: Radius.circular(24),
            bottomRight: Radius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: WorkspaceSection(
              '通过邀请连接',
              children: [
                Text(
                  '自动协商直连或中继，也可用信令协调 UDP 直连。',
                  style: TextStyle(color: colors.onPrimaryContainer),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => context.push('/sessions/new'),
                      icon: const Icon(Icons.add_link),
                      label: const Text('创建联测'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/sessions/join'),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('加入联测'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
      supporting: [
        WorkspaceSection(
          '指定验证方式',
          children: [
            for (final (link, detail) in const [
              (direct, '已知道对端地址，用 UDP 交换探针'),
              (inbound, '让另一端验证本机能否接收入站数据'),
              (echo, '使用已配置的回包服务验证响应'),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(link.icon),
                title: Text(link.title),
                subtitle: Text(detail),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(link.path),
              ),
          ],
        ),
      ],
    );
  }
}
