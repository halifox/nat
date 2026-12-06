import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class DiagnosticRecord {
  const DiagnosticRecord(this.title, this.network, this.time, this.values);

  factory DiagnosticRecord.fromJson(Map<String, dynamic> json) =>
      DiagnosticRecord(
        json['title'] as String,
        json['network'] as String,
        DateTime.parse(json['time'] as String),
        Map<String, Object?>.from(json['values'] as Map),
      );

  final String title;
  final String network;
  final DateTime time;
  final Map<String, Object?> values;

  String get id => base64Url
      .encode(
        utf8.encode(
          jsonEncode([time.toUtc().microsecondsSinceEpoch, title, network]),
        ),
      )
      .replaceAll('=', '');

  Map<String, Object?> toJson() => {
    'version': 1,
    'title': title,
    'network': network,
    'time': time.toIso8601String(),
    'values': values,
  };
}

class DiagnosticHistory extends ChangeNotifier {
  DiagnosticHistory({Directory? directory}) : _directory = directory;

  static final instance = DiagnosticHistory();
  static const _reportsChannel = MethodChannel('nat_tester/reports');

  static Future<bool> exportToAndroidDocuments(String json) async =>
      await _reportsChannel.invokeMethod<bool>('exportJson', {
        'json': json,
        'filename': 'nat-report-${DateTime.now().microsecondsSinceEpoch}.json',
      }) ??
      false;
  final Directory? _directory;
  List<DiagnosticRecord> _records = [];
  List<DiagnosticRecord> get records => List.unmodifiable(_records);
  Future<void>? _loading;
  Future<void> _pending = Future.value();

  Future<void> load() =>
      _loading ??= _load().onError((Object error, StackTrace stack) {
        _loading = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<void> _load() async {
    final file = await _file('history.json');
    if (!await file.exists()) return;
    final decoded = jsonDecode(await file.readAsString()) as List;
    _records = [
      for (final item in decoded)
        DiagnosticRecord.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    notifyListeners();
  }

  Future<void> add(DiagnosticRecord record) => _merge([record]);

  Future<int> import(String source) async {
    if (source.length > 8 * 1024 * 1024) {
      throw const FormatException('报告导入上限为 8 MiB。');
    }
    final decoded = jsonDecode(source);
    if (decoded is! List || decoded.length > 1000) {
      throw const FormatException('报告必须为 JSON 数组，最多 1000 条。');
    }
    final records = [
      for (final item in decoded)
        DiagnosticRecord.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    await _merge(records);
    return records.length;
  }

  Future<void> _merge(List<DiagnosticRecord> records) {
    return _write(() async {
      await load();
      final byId = <String, DiagnosticRecord>{};
      for (final record in [...records, ..._records]) {
        byId.putIfAbsent(record.id, () => record);
      }
      final sorted = byId.values.toList()
        ..sort((a, b) => b.time.compareTo(a.time));
      final updated = sorted.take(1000).toList();
      final file = await _file('history.json');
      await file.parent.create(recursive: true);
      final pending = File('${file.path}.tmp');
      await pending.writeAsString(jsonEncode(updated), flush: true);
      await pending.rename(file.path);
      _records = updated;
      notifyListeners();
    });
  }

  Future<void> _write(Future<void> Function() run) {
    final next = _pending.then((_) => run());
    _pending = next.catchError((Object _) {});
    return next;
  }

  String encode(Iterable<DiagnosticRecord> records) =>
      const JsonEncoder.withIndent('  ').convert(records.toList());

  Future<File> export(Iterable<DiagnosticRecord> records) async {
    final file = await _file(
      'exports/report-${DateTime.now().microsecondsSinceEpoch}.json',
    );
    await file.parent.create(recursive: true);
    return file.writeAsString(encode(records), flush: true);
  }

  Future<File> _file(String name) async {
    final directory = _directory ?? await _appDataDirectory();
    return File('${directory.path}/$name');
  }
}

Future<Directory> _appDataDirectory() async {
  final env = Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'];
  final temp = Directory.systemTemp;
  if (Platform.isAndroid) {
    final base = await DiagnosticHistory._reportsChannel.invokeMethod<String>(
      'dataDirectory',
    );
    if (base == null) throw const FileSystemException('无法打开应用文件目录。');
    return Directory('$base/NatTester');
  }
  if (Platform.isIOS) {
    return Directory('${home ?? temp.parent.path}/Documents/NatTester');
  }
  if (Platform.isMacOS) {
    return Directory(
      '${home ?? temp.path}/Library/Application Support/NatTester',
    );
  }
  if (Platform.isWindows) {
    return Directory('${env['LOCALAPPDATA'] ?? home ?? temp.path}/NatTester');
  }
  return Directory(
    '${env['XDG_DATA_HOME'] ?? '${home ?? temp.path}/.local/share'}/nat-tester',
  );
}
