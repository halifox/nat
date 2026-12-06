import 'package:flutter/foundation.dart';
import 'package:nat_tester/stun.dart';

class NatDiagnostics extends ChangeNotifier {
  static const _maxLogEntries = 200;

  bool _disposed = false;
  bool _running = false;
  NatBehaviorReport? _report;
  String? _error;
  List<(DateTime, String)> _logs = const [];

  bool get running => _running;
  NatBehaviorReport? get report => _report;
  String? get error => _error;
  List<(DateTime, String)> get logs => _logs;

  Future<void> run(
    NatDetector Function(void Function(String) onLog) configure,
  ) async {
    if (_disposed || _running) return;
    _running = true;
    _report = null;
    _error = null;
    _logs = const [];
    notifyListeners();
    try {
      final report = await configure(_recordLog).detect();
      if (!_disposed) _report = report;
    } catch (error) {
      if (!_disposed) _error = error.toString();
    } finally {
      _running = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _recordLog(String message) {
    if (_disposed) return;
    _logs = List.unmodifiable([
      ..._logs.skip(_logs.length == _maxLogEntries ? 1 : 0),
      (DateTime.now(), message),
    ]);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
