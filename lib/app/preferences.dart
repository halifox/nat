import 'package:nat_tester/storage/local_file.dart';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

enum AppLanguage {
  system(null),
  simplifiedChinese(Locale('zh', 'CN')),
  english(Locale('en'));

  const AppLanguage(this.locale);
  final Locale? locale;
}

enum QuickFamily {
  both('IPv4 与 IPv6'),
  ipv4('仅 IPv4'),
  ipv6('仅 IPv6');

  const QuickFamily(this.label);
  final String label;
}

class QuickPreset {
  const QuickPreset(this.name, this.server, this.family, {this.behaviorServer});

  factory QuickPreset.fromJson(Map<String, dynamic> value) => QuickPreset(
    value['name'] as String,
    value['server'] as String,
    QuickFamily.values.byName(value['family'] as String),
    behaviorServer: value['behaviorServer'] as String?,
  );

  final String name;
  final String server;
  final QuickFamily family;
  final String? behaviorServer;

  Map<String, String> toJson() => {
    'name': name,
    'server': server,
    'family': family.name,
    'behaviorServer': ?behaviorServer,
  };
}

class AppPreferences extends ChangeNotifier {
  AppPreferences._();

  static final instance = AppPreferences._();
  Future<void>? _load;
  ThemeMode theme = ThemeMode.system;
  AppLanguage language = AppLanguage.system;
  List<QuickPreset> presets = const [];
  final _writes = LocalWriteQueue();

  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/preferences.json');
  }

  Future<void> load() => _load ??= _read();

  Future<void> _read() async {
    final file = await _file();
    if (!await file.exists()) return;
    final stored =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final storedTheme = ThemeMode.values.byName(stored['theme'] as String);
    final storedPresets = [
      for (final preset in stored['presets'] as List)
        QuickPreset.fromJson(Map<String, dynamic>.from(preset as Map)),
    ];
    language =
        AppLanguage.values.asNameMap()[stored['language']] ??
        AppLanguage.system;
    theme = storedTheme;
    presets = List.unmodifiable(storedPresets);
    notifyListeners();
  }

  Future<void> saveTheme(ThemeMode value) =>
      _update((_, language, presets) => (value, language, presets));

  Future<void> saveLanguage(AppLanguage value) =>
      _update((theme, _, presets) => (theme, value, presets));

  Future<void> savePreset(QuickPreset value) => _update(
    (theme, language, presets) => (
      theme,
      language,
      [...presets.where((item) => item.name != value.name), value],
    ),
  );

  Future<void> removePreset(String name) => _update(
    (theme, language, presets) =>
        (theme, language, presets.where((item) => item.name != name).toList()),
  );

  Future<void> _update(
    (ThemeMode, AppLanguage, List<QuickPreset>) Function(
      ThemeMode,
      AppLanguage,
      List<QuickPreset>,
    )
    change,
  ) {
    return _writes.run(() async {
      await load();
      final (nextTheme, nextLanguage, nextPresets) = change(
        theme,
        language,
        presets,
      );
      final file = await _file();
      await replaceLocalFile(
        file,
        jsonEncode({
          'theme': nextTheme.name,
          'language': nextLanguage.name,
          'presets': nextPresets.map((preset) => preset.toJson()).toList(),
        }),
      );
      theme = nextTheme;
      language = nextLanguage;
      presets = List.unmodifiable(nextPresets);
      notifyListeners();
    });
  }
}
