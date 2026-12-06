import 'package:flutter/foundation.dart';
import 'package:nat_tester/stun.dart';

sealed class TurnDiagnosticOutcome {
  const TurnDiagnosticOutcome();
}

class TurnDiagnosticSuccess extends TurnDiagnosticOutcome {
  const TurnDiagnosticSuccess(this.report);

  final TurnProbeResult report;
}

class TurnDiagnosticFailure extends TurnDiagnosticOutcome {
  const TurnDiagnosticFailure(this.reason, {this.unsupported = false});

  final String? reason;
  final bool unsupported;
}

enum TurnDiagnosticStatus { idle, running, stopping, cancelled }

class TurnDiagnostics extends ChangeNotifier {
  bool _disposed = false;
  TurnDiagnosticStatus _status = TurnDiagnosticStatus.idle;
  List<String> _progress = const [];
  Map<String, TurnDiagnosticOutcome> _results = const {};

  TurnDiagnosticStatus get status => _status;
  bool get busy =>
      _status == TurnDiagnosticStatus.running ||
      _status == TurnDiagnosticStatus.stopping;
  List<String> get progress => _progress;
  Map<String, TurnDiagnosticOutcome> get results => _results;
  bool get _shouldCancel =>
      _disposed || _status == TurnDiagnosticStatus.stopping;

  Future<void> run(
    String target,
    String username,
    String password, {
    required List<TurnTransport?> transports,
    required TurnRelayTransport relayTransport,
    required TurnAddressFamily serverFamily,
    required TurnAddressFamily relayFamily,
  }) async {
    if (_disposed || busy) return;
    _status = TurnDiagnosticStatus.running;
    _progress = const [];
    _results = const {};
    notifyListeners();
    try {
      for (final transport in transports) {
        if (_shouldCancel) break;
        final name = transport?.name.toUpperCase() ?? 'diagnostic.turnAutoTransport';
        TurnDiagnosticOutcome outcome;
        try {
          final report = await probeTurn(
            target,
            username,
            password,
            transport: transport,
            relayTransport: relayTransport,
            serverFamily: serverFamily,
            relayFamily: relayFamily,
            shouldCancel: () => _shouldCancel,
            onLog: (message) {
              if (_disposed) return;
              _progress = List.unmodifiable([..._progress, '$name · $message']);
              notifyListeners();
            },
          );
          outcome = TurnDiagnosticSuccess(report);
        } on TurnProbeCancelled {
          break;
        } on UnsupportedError catch (error) {
          outcome = TurnDiagnosticFailure(error.message, unsupported: true);
        } on Exception catch (error) {
          outcome = TurnDiagnosticFailure(error.toString());
        }
        if (_disposed) break;
        _results = Map.unmodifiable({..._results, name: outcome});
        notifyListeners();
      }
    } finally {
      if (!_disposed) {
        _status = _shouldCancel
            ? TurnDiagnosticStatus.cancelled
            : TurnDiagnosticStatus.idle;
        notifyListeners();
      }
    }
  }

  void cancel() {
    if (_disposed || _status != TurnDiagnosticStatus.running) return;
    _status = TurnDiagnosticStatus.stopping;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
