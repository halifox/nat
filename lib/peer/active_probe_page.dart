import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'dart:async';
import 'dart:io';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

import 'controlled_probe.dart';
import 'signaling_client.dart';

class ActiveProbePage extends StatefulWidget {
  const ActiveProbePage({super.key});

  @override
  State<ActiveProbePage> createState() => _ActiveProbePageState();
}

class _ActiveProbePageState extends State<ActiveProbePage> {
  AppLocalizations get l10n => AppLocalizations.of(context)!;

  final _server = TextEditingController();
  final _seconds = TextEditingController(text: '0');
  final _address = TextEditingController();
  final _port = TextEditingController(text: '0');
  SignalingClient? _client;
  void Function()? _cancelSocket;
  bool _busy = false;
  String? _error;
  ControlledProbeResult? _result;
  ProbeTransport _transport = ProbeTransport.udp;

  Map<String, Object?> get _values {
    final result = _result!;
    return {
      'transport': _transport.name.toUpperCase(),
      'localSourcePort': result.localPort,
      'serverStatus': result.observation.status,
      'observedAddress': result.observation.address,
      'observedPort': result.observation.port,
      'replyReceived': result.elapsed != null,
      'roundTripMs': result.elapsed?.inMilliseconds,
    };
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    SignalingClient? client;
    PairingSession? session;
    try {
      final idle = int.tryParse(_seconds.text.trim());
      final port = int.tryParse(_port.text.trim());
      final source = _address.text.trim();
      final address = source.isEmpty ? null : InternetAddress.tryParse(source);
      if (idle == null ||
          idle < 0 ||
          idle > 120 ||
          port == null ||
          port < 0 ||
          port > 65535 ||
          (source.isNotEmpty && address == null)) {
        throw FormatException(l10n.checkLocalProbeSettings);
      }
      client = SignalingClient(_server.text);
      _client = client;
      final active = await client.create();
      session = active;
      if (!mounted || _client != client) return;
      final result = await runControlledProbe(
        client: client,
        session: active,
        idle: Duration(seconds: idle),
        transport: _transport,
        bindAddress: address,
        bindPort: port,
        onCancel: (close) {
          if (_client == client) {
            _cancelSocket = close;
          } else {
            close();
          }
        },
      );
      if (mounted && _client == client) setState(() => _result = result);
    } catch (error) {
      if (mounted && _client == client) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (client != null && session != null) {
        try {
          await client.end(session).timeout(const Duration(seconds: 2));
        } catch (_) {
          // Server lease expiry still expires the ticket.
        }
      }
      client?.close();
      if (_client == client) {
        _client = null;
        _cancelSocket = null;
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  void _cancel() {
    _cancelSocket?.call();
    _client?.close();
    _client = null;
    if (mounted) {
      setState(() {
        _busy = false;
        _error = l10n.probeCancelled;
      });
    }
  }

  @override
  void dispose() {
    _cancelSocket?.call();
    _client?.close();
    _server.dispose();
    _seconds.dispose();
    _address.dispose();
    _port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WorkspacePanes(
    primary: [
      WorkspaceHeader(
        l10n.controlledEchoPage,
        description: l10n.controlledEchoHelp,
      ),
      DiagnosticPanel(
        title: l10n.controlledProbe,
        children: [
          Text(l10n.controlledProbeInstructions),
          TextField(
            controller: _server,
            enabled: !_busy,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: l10n.probeServerHttps,
              suffixIcon: ServerPicker(
                kinds: const {NodeKind.signaling},
                controller: _server,
                enabled: !_busy,
              ),
            ),
          ),
          DropdownButtonFormField<ProbeTransport>(
            isExpanded: true,
            initialValue: _transport,
            decoration: InputDecoration(labelText: l10n.transport),
            items: [
              for (final transport in ProbeTransport.values)
                DropdownMenuItem(
                  value: transport,
                  child: Text(transport.name.toUpperCase()),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) {
                    if (value != null) {
                      setState(() {
                        _transport = value;
                        _result = null;
                      });
                    }
                  },
          ),
          TextField(
            controller: _address,
            enabled: !_busy,
            decoration: InputDecoration(labelText: l10n.optionalLocalBindIp),
          ),
          TextField(
            controller: _port,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.localPortAuto),
          ),
          TextField(
            controller: _seconds,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.echoDelay),
          ),
          if (_busy) WorkspaceProgress(label: l10n.working),
          M3EButton.filled(
            onPressed: _busy ? _cancel : () => unawaited(_run()),
            child: Text(_busy ? l10n.cancelProbe : l10n.startProbe),
          ),
        ],
      ),
    ],
    emptySupporting: l10n.probeResultsPlaceholder,
    supporting: [
      if (_error case final String error) DiagnosticError(error),
      if (_result != null)
        DiagnosticPanel(
          title: l10n.echoObservation,
          children: [
            DiagnosticValues({
              l10n.transport: _values['transport'],
              l10n.localSourcePort: _values['localSourcePort'],
              l10n.serverTaskStatus: _values['serverStatus'],
              l10n.observedAddress: _values['observedAddress'],
              l10n.observedPort: _values['observedPort'],
              l10n.replyReceived: _values['replyReceived'] == true
                  ? l10n.replyYes
                  : l10n.replyNo,
              l10n.roundTrip: _values['roundTripMs'] == null
                  ? null
                  : "${_values['roundTripMs']} ms",
            }),
            OutlinedButton(
              onPressed: () =>
                  saveDiagnostic(context, 'controlledEcho', _values),
              child: Text(l10n.saveResult),
            ),
          ],
        ),
    ],
  );
}
