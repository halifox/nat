import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EProgressIndicator;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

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
    builder: (context, snapshot) => DiagnosticLayout(
      children: [
        if (snapshot.connectionState != ConnectionState.done)
          const M3EProgressIndicator.linearWavy(semanticsLabel: '正在处理'),
        if (snapshot.hasError) DiagnosticError('设置读取失败：${snapshot.error}'),
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError)
          DiagnosticPanel(
            title: '外观',
            children: [
              ListenableBuilder(
                listenable: _preferences,
                builder: (context, _) => DropdownButton<ThemeMode>(
                  value: _preferences.theme,
                  items: const [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text('跟随系统'),
                    ),
                    DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
                    DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
                  ],
                  onChanged: (value) async {
                    if (value == null) return;
                    try {
                      await _preferences.saveTheme(value);
                    } catch (error) {
                      if (context.mounted) _message(context, '保存失败：$error');
                    }
                  },
                ),
              ),
            ],
          ),
        DiagnosticPanel(
          title: '诊断与数据',
          children: [
            ListTile(
              title: const Text('服务器目录'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/servers'),
            ),
            ListTile(
              title: const Text('一键检测预设'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/presets'),
            ),
            ListTile(
              title: const Text('网络与相机权限'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/permissions'),
            ),
            ListTile(
              title: const Text('历史与导出'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/reports'),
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
