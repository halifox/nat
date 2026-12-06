import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/diagnostics/turn_diagnostics.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

enum TurnDiagnosticsMode { single, transports, lifecycle }

class TurnDiagnosticsPage extends HookWidget {
  const TurnDiagnosticsPage({
    this.mode = TurnDiagnosticsMode.single,
    this.initialServer,
    super.key,
  });

  final TurnDiagnosticsMode mode;
  final String? initialServer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final server = useTextEditingController(text: initialServer);
    final username = useTextEditingController();
    final password = useTextEditingController();
    final transport = useState<TurnTransport?>(null);
    final serverFamily = useState(TurnAddressFamily.auto);
    final relayTransport = useState(TurnRelayTransport.udp);
    final relayFamily = useState(TurnAddressFamily.auto);
    final diagnostics = useMemoized(TurnDiagnostics.new);
    useListenable(diagnostics);
    useEffect(() => diagnostics.dispose, [diagnostics]);
    final matrix = mode == TurnDiagnosticsMode.transports;
    final busy = diagnostics.busy;
    final progress = diagnostics.progress;
    final results = {
      for (final entry in diagnostics.results.entries)
        entry.key: switch (entry.value) {
          TurnDiagnosticSuccess(:final report) => _resultValues(report),
          TurnDiagnosticFailure(:final reason, :final unsupported) => {
            'status': unsupported ? 'unsupported' : 'failed',
            'reason': reason,
          },
        },
    };
    final status = switch (diagnostics.status) {
      TurnDiagnosticStatus.stopping => l10n.turnStopping,
      TurnDiagnosticStatus.cancelled => l10n.turnCancelled,
      _ => null,
    };

    final title = switch (mode) {
      TurnDiagnosticsMode.single => l10n.turnRelayVerification,
      TurnDiagnosticsMode.transports => l10n.turnTransportMatrix,
      TurnDiagnosticsMode.lifecycle => l10n.turnAllocationLifecycle,
    };
    final saved = <String, Object?>{
      'clientAddressFamily': serverFamily.value.name,
      'relayAddressFamily': relayFamily.value.name,
      'relayTransport': relayTransport.value.name.toUpperCase(),
      'tests': results,
      'protocolSteps': progress,
    };
    return WorkspacePanes(
      emptySupporting: l10n.runForEvidence,
      primary: [
        WorkspaceHeader(title, description: l10n.turnDescription),
        DiagnosticPanel(
          title: l10n.turnTestConfiguration,
          children: [
            if (matrix) Text(l10n.turnMatrixHostHelp),
            TextField(
              controller: server,
              enabled: !busy,
              decoration: InputDecoration(
                labelText: l10n.turnServerAddress,
                suffixIcon: ServerPicker(
                  kinds: {NodeKind.turn},
                  controller: server,
                  enabled: !busy,
                ),
                hintText: matrix ? 'example.net' : 'turn:example.net:3478',
              ),
            ),
            DiagnosticColumns(
              children: [
                TextField(
                  controller: username,
                  enabled: !busy,
                  decoration: InputDecoration(labelText: l10n.username),
                ),
                TextField(
                  controller: password,
                  enabled: !busy,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: l10n.password),
                ),
                if (!matrix)
                  DropdownButtonFormField<TurnTransport?>(
                    isExpanded: true,
                    initialValue: transport.value,
                    decoration: InputDecoration(labelText: l10n.clientToServer),
                    items: [
                      DropdownMenuItem(child: Text(l10n.useAddressTransport)),
                      for (final value in TurnTransport.values)
                        DropdownMenuItem(
                          value: value,
                          child: Text(value.name.toUpperCase()),
                        ),
                    ],
                    onChanged: busy ? null : (value) => transport.value = value,
                  ),
                DropdownButtonFormField<TurnRelayTransport>(
                  isExpanded: true,
                  initialValue: relayTransport.value,
                  decoration: InputDecoration(labelText: l10n.serverToPeer),
                  onChanged: busy
                      ? null
                      : (value) => relayTransport.value =
                            value ?? TurnRelayTransport.udp,
                  items: const [
                    DropdownMenuItem(
                      value: TurnRelayTransport.udp,
                      child: Text('UDP'),
                    ),
                    DropdownMenuItem(
                      value: TurnRelayTransport.tcp,
                      child: Text('TCP (RFC 6062)'),
                    ),
                  ],
                ),
                _familyField(
                  l10n,
                  l10n.clientAddressFamily,
                  serverFamily.value,
                  busy
                      ? null
                      : (value) => serverFamily.value =
                            value ?? TurnAddressFamily.auto,
                ),
                _familyField(
                  l10n,
                  l10n.relayAddressFamily,
                  relayFamily.value,
                  busy
                      ? null
                      : (value) =>
                            relayFamily.value = value ?? TurnAddressFamily.auto,
                ),
              ],
            ),
            if (busy) WorkspaceProgress(label: l10n.working),
            if (status case final message?) Text(message),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                M3EButton.filled(
                  onPressed: busy
                      ? null
                      : () => diagnostics.run(
                          server.text,
                          username.text.trim(),
                          password.text,
                          transports: matrix
                              ? TurnTransport.values
                              : [transport.value],
                          relayTransport: relayTransport.value,
                          serverFamily: serverFamily.value,
                          relayFamily: relayFamily.value,
                        ),
                  icon: const Icon(Icons.swap_horiz),
                  label: Text(
                    matrix ? l10n.testTransportMatrix : l10n.testTurnRelay,
                  ),
                ),
                if (busy)
                  M3EButton.outlined(
                    onPressed: diagnostics.cancel,
                    child: Text(l10n.stopTest),
                  ),
              ],
            ),
          ],
        ),
      ],
      supporting: [
        if (progress.isNotEmpty)
          DiagnosticPanel(
            title: l10n.protocolSteps,
            children: [
              for (final step in progress)
                SelectableOutput(localizeDiagnosticText(l10n, step)),
            ],
          ),
        for (final entry in results.entries)
          DiagnosticPanel(
            title: localizeDiagnosticText(l10n, entry.key),
            children: [
              DiagnosticValues({
                for (final field in entry.value.entries)
                  _resultLabel(l10n, field.key): switch (field) {
                    MapEntry(key: 'status', value: 'succeeded') =>
                      l10n.relaySucceeded,
                    MapEntry(key: 'status', value: 'unsupported') =>
                      l10n.relayUnsupported,
                    MapEntry(key: 'status', value: 'failed') =>
                      l10n.relayFailed,
                    MapEntry(key: 'releaseConfirmed', value: true) =>
                      l10n.releaseAcknowledged,
                    MapEntry(key: 'releaseConfirmed', value: false) =>
                      l10n.releaseNotAcknowledged,
                    MapEntry(key: 'reason', value: final String reason) =>
                      localizeDiagnosticText(l10n, reason),
                    _ => field.value,
                  },
              }),
            ],
          ),
        if (results.isNotEmpty && !busy)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () =>
                  saveDiagnostic(context, 'turn.${mode.name}', saved),
              icon: const Icon(Icons.bookmark_add_outlined),
              label: Text(l10n.saveResult),
            ),
          ),
      ],
    );
  }

  static DropdownButtonFormField<TurnAddressFamily> _familyField(
    AppLocalizations l10n,
    String label,
    TurnAddressFamily family,
    ValueChanged<TurnAddressFamily?>? onChanged,
  ) => DropdownButtonFormField(
    isExpanded: true,
    initialValue: family,
    decoration: InputDecoration(labelText: label),
    onChanged: onChanged,
    items: [
      for (final value in TurnAddressFamily.values)
        DropdownMenuItem(
          value: value,
          child: Text(
            value == TurnAddressFamily.auto
                ? l10n.automatic
                : _familyName(value),
          ),
        ),
    ],
  );

  static String _familyName(TurnAddressFamily family) => switch (family) {
    TurnAddressFamily.auto => 'auto',
    TurnAddressFamily.ipv4 => 'IPv4',
    TurnAddressFamily.ipv6 => 'IPv6',
  };

  static Map<String, Object?> _resultValues(TurnProbeResult report) => {
    'status': 'succeeded',
    'serverEndpoint': report.server,
    'clientToServer': report.transport.name.toUpperCase(),
    'serverToPeer': report.relayTransport.name.toUpperCase(),
    'relayA': report.firstRelay,
    'relayB': report.secondRelay,
    if (report.relayTransport == TurnRelayTransport.udp) ...{
      'sendDataRoundTripMs': _milliseconds(report.sendDataRoundTrip),
      'channelDataRoundTripMs': _milliseconds(report.channelDataRoundTrip),
    } else
      'tcpRelayRoundTripMs': _milliseconds(report.tcpRelayRoundTrip),
    'initialLifetimeSeconds': _seconds(report.initialLifetime),
    'refreshedLifetimeSeconds': _seconds(report.refreshedLifetime),
    'releaseConfirmed': report.releaseConfirmed == true,
  };

  static double? _milliseconds(Duration? duration) =>
      duration == null ? null : duration.inMicroseconds / 1000;

  static int? _seconds(Duration? duration) => duration?.inSeconds;
}

String _resultLabel(AppLocalizations l10n, String field) => switch (field) {
  'status' => l10n.status,
  'reason' => l10n.reason,
  'clientAddressFamily' => l10n.clientAddressFamily,
  'relayAddressFamily' => l10n.relayAddressFamily,
  'relayTransport' => l10n.relayTransport,
  'tests' => l10n.tests,
  'protocolSteps' => l10n.protocolSteps,
  'serverEndpoint' => l10n.serverEndpoint,
  'clientToServer' => l10n.clientToServer,
  'serverToPeer' => l10n.serverToPeer,
  'relayA' => l10n.relayA,
  'relayB' => l10n.relayB,
  'sendDataRoundTripMs' => l10n.sendDataRoundTripMs,
  'channelDataRoundTripMs' => l10n.channelDataRoundTripMs,
  'tcpRelayRoundTripMs' => l10n.tcpRelayRoundTripMs,
  'initialLifetimeSeconds' => l10n.initialLifetimeSeconds,
  'refreshedLifetimeSeconds' => l10n.refreshedLifetimeSeconds,
  'releaseConfirmed' => l10n.releaseConfirmed,
  _ => field,
};
