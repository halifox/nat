import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    final directory = Directory(
      Platform.environment['NAT_UI_EVIDENCE_DIR'] ?? testOutputsDirectory,
    );
    await directory.create(recursive: true);
    final frames = Map<String, String>.from(data?['frames'] as Map? ?? {});
    for (final entry in frames.entries) {
      await File.fromUri(
        directory.uri.resolve('${entry.key}.png'),
      ).writeAsBytes(base64Decode(entry.value));
    }
    stdout.writeln('Saved ${frames.length} screenshots to ${directory.path}');
  },
  writeResponseOnFailure: true,
);
