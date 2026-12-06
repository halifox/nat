import 'package:nat_tester/storage/local_file.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:nat_tester/storage/report_platform.dart';

const _legacyReportLabels = {
  '可达 (Reachable)': '可达',
  'UDP 被阻断 (UDP Blocked)': 'UDP 被阻断',
  '待判定 (Undetermined)': '待判定',
  '端点无关型 (Endpoint-Independent)': '端点无关型',
  '地址相关型 (Address-Dependent)': '地址相关型',
  '地址与端口相关型 (Address-and-Port-Dependent)': '地址与端口相关型',
  '服务端不支持 (Unsupported)': '服务端不支持',
  '支持 (Yes)': '支持',
  '不支持 (No)': '不支持',
  '无法探测 (Unsupported)': '无法探测',
  '支持 (Supported)': '支持',
  '不支持 (Unsupported)': '不支持',
  '未知 (Unknown)': '未知',
  '开放互联网 (Open Internet)': '开放互联网',
  '完全圆锥型 (Full Cone NAT)': '完全圆锥型',
  '受限圆锥型 (Restricted Cone NAT)': '受限圆锥型',
  '端口受限圆锥型 (Port-Restricted Cone NAT)': '端口受限圆锥型',
  '对称型 (Symmetric NAT)': '对称型',
  '对称型 UDP 防火墙 (Symmetric UDP Firewall)': '对称型 UDP 防火墙',
  '是 (Yes)': '是',
  '否 (No)': '否',
};

final _legacyDuration = RegExp(
  r'^(\d+ 毫秒|\d+ 秒|\d+ 分钟|\d+ 小时(?: \d+ 分钟)?) \(\d+ (?:ms|s|min|h)(?: \d+ min)?\)$',
);

Object? _normalizeReportValue(String key, Object? value) {
  if (value is! String) return value;
  if (key == '映射存活时间') {
    return _legacyDuration.firstMatch(value)?.group(1) ?? value;
  }
  return _legacyReportLabels[value] ?? value;
}

class DiagnosticRecord {
  const DiagnosticRecord(
    this.title,
    this.network,
    this.time,
    this.values, {
    this.version = 2,
  });

  factory DiagnosticRecord.fromJson(Map<String, dynamic> json) =>
      DiagnosticRecord(
        json['title'] as String,
        json['network'] as String,
        DateTime.parse(json['time'] as String),
        Map<String, Object?>.from(
          json['values'] as Map,
        ).map((key, value) => MapEntry(key, _normalizeReportValue(key, value))),
        version: json['version'] as int? ?? 1,
      );

  final int version;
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
    'version': version,
    'title': title,
    'network': network,
    'time': time.toIso8601String(),
    'values': values,
  };
}

class DiagnosticHistory extends ChangeNotifier {
  DiagnosticHistory({Directory? directory}) : _directory = directory;

  static final _instance = DiagnosticHistory();

  @visibleForTesting
  static DiagnosticHistory? testInstance;

  static DiagnosticHistory get instance => testInstance ?? _instance;
  static Future<bool> exportToAndroidDocuments(String json) =>
      exportAndroidReport(json);
  final Directory? _directory;
  List<DiagnosticRecord> _records = [];
  List<DiagnosticRecord> get records => List.unmodifiable(_records);
  Future<void>? _loading;
  final _writes = LocalWriteQueue();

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
      throw const FormatException('diagnostic.reportTooLarge');
    }
    final decoded = jsonDecode(source);
    if (decoded is! List || decoded.length > 1000) {
      throw const FormatException('diagnostic.reportArrayRequired');
    }
    final records = [
      for (final item in decoded)
        DiagnosticRecord.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    await _merge(records);
    return records.length;
  }

  Future<void> _merge(List<DiagnosticRecord> records) {
    return _writes.run(() async {
      await load();
      final byId = <String, DiagnosticRecord>{};
      for (final record in [...records, ..._records]) {
        byId.putIfAbsent(record.id, () => record);
      }
      final sorted = byId.values.toList()
        ..sort((a, b) => b.time.compareTo(a.time));
      final updated = sorted.take(1000).toList();
      final file = await _file('history.json');
      await replaceLocalFile(file, jsonEncode(updated));
      _records = updated;
      notifyListeners();
    });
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
    final directory = _directory ?? await reportDataDirectory();
    return File('${directory.path}/$name');
  }
}
