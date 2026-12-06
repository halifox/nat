import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _preferences = AppPreferences.instance;
  late final _loading = _preferences.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loading,
    builder: (context, snapshot) => WorkspacePanes(
      primary: [
        const WorkspaceHeader('配置诊断环境'),
        WorkspaceSection(
          '节点与预设',
          children: [
            for (final (label, detail, path, icon) in const [
              (
                '服务器目录',
                '新增、收藏、导入节点或在工具中打开',
                '/settings/servers',
                Icons.dns_outlined,
              ),
              (
                '一键检测预设',
                '复用节点、地址族和网络备注',
                '/settings/presets',
                Icons.tune_rounded,
              ),
              (
                '网络与相机权限',
                '查看联测、发现网关和扫码所需的权限',
                '/settings/permissions',
                Icons.shield_outlined,
              ),
              ('历史与导出', '查看、比较和导出已有报告', '/reports', Icons.description_outlined),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon),
                title: Text(label),
                subtitle: Text(detail),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(path),
              ),
          ],
        ),
      ],
      supporting: [
        if (snapshot.connectionState != ConnectionState.done)
          const WorkspaceProgress(label: '正在读取设置'),
        if (snapshot.hasError) DiagnosticError('设置读取失败：${snapshot.error}'),
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError)
          WorkspaceSection(
            '外观',
            children: [
              ListenableBuilder(
                listenable: _preferences,
                builder: (context, _) => RadioGroup<ThemeMode>(
                  groupValue: _preferences.theme,
                  onChanged: (value) async {
                    if (value == null) return;
                    try {
                      await _preferences.saveTheme(value);
                    } catch (error) {
                      if (context.mounted) _message(context, '保存失败：$error');
                    }
                  },
                  child: const Column(
                    children: [
                      RadioListTile(
                        value: ThemeMode.system,
                        title: Text('跟随系统'),
                      ),
                      RadioListTile(value: ThemeMode.light, title: Text('浅色')),
                      RadioListTile(value: ThemeMode.dark, title: Text('深色')),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

class PermissionsPage extends StatelessWidget {
  const PermissionsPage({super.key});

  @override
  Widget build(BuildContext context) => const DiagnosticLayout(
    children: [
      DiagnosticPanel(
        title: '网络访问',
        children: [
          Text('局域网联测需要系统允许访问本地网络。Windows 和 Linux 接收入站连接时，还需确认防火墙规则。'),
          Text('手机的长时间检测请保持应用在前台。离开前台或切换网络可能影响当前结果。'),
        ],
      ),
      DiagnosticPanel(
        title: '相机',
        children: [Text('扫码加入联测时使用相机。也可以直接输入短码或粘贴邀请。')],
      ),
    ],
  );
}

class PresetsPage extends StatefulWidget {
  const PresetsPage({super.key});

  @override
  State<PresetsPage> createState() => _PresetsPageState();
}

class _PresetsPageState extends State<PresetsPage> {
  final _preferences = AppPreferences.instance;
  late final _loading = _preferences.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loading,
    builder: (context, snapshot) => DiagnosticLayout(
      children: [
        if (snapshot.hasError) DiagnosticError('预设读取失败：${snapshot.error}'),
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError)
          ListenableBuilder(
            listenable: _preferences,
            builder: (context, _) => DiagnosticPanel(
              title: '一键检测预设',
              children: [
                if (_preferences.presets.isEmpty)
                  const Text('在一键检测页面填写服务器和地址族后，即可保存预设。'),
                for (final preset in _preferences.presets)
                  ListTile(
                    title: Text(preset.name),
                    subtitle: Text('${preset.server} · ${preset.family.label}'),
                    onTap: () => context.go(
                      Uri(
                        path: '/tools/quick',
                        queryParameters: {'preset': preset.name},
                      ).toString(),
                    ),
                    trailing: IconButton(
                      tooltip: '移除预设',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        try {
                          await _preferences.removePreset(preset.name);
                        } catch (error) {
                          if (context.mounted) _message(context, '移除失败：$error');
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

void _message(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(message)));
