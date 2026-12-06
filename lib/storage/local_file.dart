import 'dart:io';

Future<void> replaceLocalFile(File file, String contents) async {
  await file.parent.create(recursive: true);
  final temporary = File('${file.path}.tmp');
  await temporary.writeAsString(contents, flush: true);
  await temporary.rename(file.path);
}

class LocalWriteQueue {
  Future<void> _pending = Future.value();

  Future<void> run(Future<void> Function() write) {
    final next = _pending.then((_) => write());
    _pending = next.catchError((Object _) {});
    return next;
  }
}
