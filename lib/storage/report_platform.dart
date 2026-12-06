import 'dart:io';

import 'package:flutter/services.dart';

const _reportsChannel = MethodChannel('nat_tester/reports');

Future<bool> exportAndroidReport(String json) async =>
    await _reportsChannel.invokeMethod<bool>('exportJson', {
      'json': json,
      'filename': 'nat-report-${DateTime.now().microsecondsSinceEpoch}.json',
    }) ??
    false;
Future<Directory> reportDataDirectory() async {
  final env = Platform.environment;
  final home = env['HOME'] ?? env['USERPROFILE'];
  final temp = Directory.systemTemp;
  if (Platform.isAndroid) {
    final base = await _reportsChannel.invokeMethod<String>('dataDirectory');
    if (base == null) throw const FileSystemException('diagnostic.appDirectoryUnavailable');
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
