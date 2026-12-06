import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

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
  List<QuickPreset> presets = const [];
  Future<void> _pending = Future.value();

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
    theme = storedTheme;
    presets = List.unmodifiable(storedPresets);
    notifyListeners();
  }

  Future<void> saveTheme(ThemeMode value) =>
      _update((_, presets) => (value, presets));

  Future<void> savePreset(QuickPreset value) => _update(
    (theme, presets) =>
        (theme, [...presets.where((item) => item.name != value.name), value]),
  );

  Future<void> removePreset(String name) => _update(
    (theme, presets) =>
        (theme, presets.where((item) => item.name != name).toList()),
  );

  Future<void> _update(
    (ThemeMode, List<QuickPreset>) Function(ThemeMode, List<QuickPreset>)
    change,
  ) {
    final operation = _pending.then((_) async {
      await load();
      final (nextTheme, nextPresets) = change(theme, presets);
      final file = await _file();
      await file.parent.create(recursive: true);
      final pending = File('${file.path}.tmp');
      await pending.writeAsString(
        jsonEncode({
          'theme': nextTheme.name,
          'presets': nextPresets.map((preset) => preset.toJson()).toList(),
        }),
        flush: true,
      );
      await pending.rename(file.path);
      theme = nextTheme;
      presets = List.unmodifiable(nextPresets);
      notifyListeners();
    });
    _pending = operation.catchError((Object _) {});
    return operation;
  }
}
