import 'package:nat_tester/l10n/app_localizations.dart';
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return FutureBuilder<void>(
      future: _loading,
      builder: (context, snapshot) => WorkspacePanes(
        primary: [
          WorkspaceHeader(l10n.configureDiagnostics),
          WorkspaceSection(
            l10n.serversAndPresets,
            children: [
              for (final (label, detail, path, icon) in [
                (
                  l10n.serverDirectory,
                  l10n.serverDirectoryDetail,
                  '/settings/servers',
                  Icons.dns_outlined,
                ),
                (
                  l10n.quickScanPresets,
                  l10n.quickScanPresetsDetail,
                  '/settings/presets',
                  Icons.tune_rounded,
                ),
                (
                  l10n.networkAndCameraPermissions,
                  l10n.networkAndCameraPermissionsDetail,
                  '/settings/permissions',
                  Icons.shield_outlined,
                ),
                (
                  l10n.historyAndExport,
                  l10n.historyAndExportDetail,
                  '/reports',
                  Icons.description_outlined,
                ),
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
          if (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError)
            WorkspaceSection(
              l10n.language,
              children: [
                DropdownButton<AppLanguage>(
                  value: _preferences.language,
                  items: [
                    DropdownMenuItem(
                      value: AppLanguage.system,
                      child: Text(l10n.systemLanguage),
                    ),
                    const DropdownMenuItem(
                      value: AppLanguage.simplifiedChinese,
                      child: Text('简体中文'),
                    ),
                    const DropdownMenuItem(
                      value: AppLanguage.english,
                      child: Text('English'),
                    ),
                  ],
                  onChanged: (language) async {
                    if (language == null) return;
                    try {
                      await _preferences.saveLanguage(language);
                    } catch (error) {
                      if (context.mounted) {
                        _message(context, l10n.settingsSaveError('$error'));
                      }
                    }
                  },
                ),
              ],
            ),
          if (snapshot.connectionState != ConnectionState.done)
            WorkspaceProgress(label: l10n.loadingSettings),
          if (snapshot.hasError)
            DiagnosticError(l10n.settingsLoadError('${snapshot.error}')),
          if (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError)
            WorkspaceSection(
              l10n.appearance,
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
                        if (context.mounted) {
                          _message(context, l10n.settingsSaveError('$error'));
                        }
                      }
                    },
                    child: Column(
                      children: [
                        RadioListTile(
                          value: ThemeMode.system,
                          title: Text(l10n.systemLanguage),
                        ),
                        RadioListTile(
                          value: ThemeMode.light,
                          title: Text(l10n.lightTheme),
                        ),
                        RadioListTile(
                          value: ThemeMode.dark,
                          title: Text(l10n.darkTheme),
                        ),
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
}

class PermissionsPage extends StatelessWidget {
  const PermissionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DiagnosticLayout(
      children: [
        DiagnosticPanel(
          title: l10n.networkAccess,
          children: [
            Text(l10n.networkAccessDetail),
            Text(l10n.foregroundDetail),
          ],
        ),
        DiagnosticPanel(
          title: l10n.camera,
          children: [Text(l10n.cameraDetail)],
        ),
      ],
    );
  }
}

class PresetsPage extends StatefulWidget {
  const PresetsPage({super.key});

  @override
  State<PresetsPage> createState() => _PresetsPageState();
}

class _PresetsPageState extends State<PresetsPage> {
  AppLocalizations get l10n => AppLocalizations.of(context)!;
  final _preferences = AppPreferences.instance;
  late final _loading = _preferences.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loading,
    builder: (context, snapshot) => DiagnosticLayout(
      children: [
        if (snapshot.hasError)
          DiagnosticError(l10n.presetReadFailed('${snapshot.error}')),
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError)
          ListenableBuilder(
            listenable: _preferences,
            builder: (context, _) => DiagnosticPanel(
              title: l10n.quickScanPresets,
              children: [
                if (_preferences.presets.isEmpty) Text(l10n.quickPresetHelp),
                for (final preset in _preferences.presets)
                  ListTile(
                    title: Text(preset.name),
                    subtitle: Text(
                      '${preset.server} · ${switch (preset.family) {
                        QuickFamily.both => l10n.bothAddressFamilies,
                        QuickFamily.ipv4 => l10n.ipv4Only,
                        QuickFamily.ipv6 => l10n.ipv6Only,
                      }}',
                    ),
                    onTap: () => context.go(
                      Uri(
                        path: '/tools/quick',
                        queryParameters: {'preset': preset.name},
                      ).toString(),
                    ),
                    trailing: IconButton(
                      tooltip: l10n.removePreset,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        try {
                          await _preferences.removePreset(preset.name);
                        } catch (error) {
                          if (context.mounted) {
                            _message(
                              context,
                              l10n.presetRemoveFailed('$error'),
                            );
                          }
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
