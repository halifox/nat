import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/diagnostics/turn_diagnostics.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class DirectPage extends HookWidget {
  const DirectPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final server = useTextEditingController(text: defaultStunServer);
    final peer = useTextEditingController();
    final session = useState<DirectProbeSession?>(null);
    final activeSession = useRef<DirectProbeSession?>(null);
    final busy = useState(false);
    final testing = useState(false);
    final failure = useState<String?>(null);
    final results = useState<List<DirectProbeResult>>([]);
    useEffect(
      () => () {
        activeSession.value?.close();
      },
      const [],
    );

    Future<void> prepare() async {
      busy.value = true;
      failure.value = null;
      results.value = [];
      try {
        final previous = activeSession.value;
        activeSession.value = null;
        session.value = null;
        await previous?.close();
        final opened = await DirectProbeSession.open(server.text);
        if (!context.mounted) {
          await opened.close();
          return;
        }
        activeSession.value = opened;
        session.value = opened;
      } catch (error) {
        if (context.mounted) failure.value = error.toString();
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    Future<void> test(DirectProbeSession active) async {
      testing.value = true;
      failure.value = null;
      results.value = [];
      try {
        final report = await active.test(peer.text);
        if (context.mounted && activeSession.value == active) {
          results.value = report;
        }
      } catch (error) {
        if (context.mounted && activeSession.value == active) {
          failure.value = error.toString();
        }
      } finally {
        if (context.mounted) testing.value = false;
      }
    }

    final active = session.value;
    return WorkspacePanes(
      emptySupporting: l10n.directUdpEvidenceHelp,
      primary: [
        WorkspaceHeader(l10n.manualUdpDirect),
        DiagnosticPanel(
          title: l10n.twoDeviceTest,
          children: [
            Text(l10n.directUdpInstructions),
            TextField(
              controller: server,
              enabled: !busy.value && !testing.value,
              decoration: InputDecoration(
                labelText: l10n.mappingStunServer,
                suffixIcon: ServerPicker(
                  controller: server,
                  kinds: const {NodeKind.stun, NodeKind.behavior},
                  enabled: !busy.value && !testing.value,
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: M3EButton.tonal(
                onPressed: busy.value || testing.value ? null : prepare,
                icon: const Icon(Icons.key_outlined),
                label: Text(
                  active == null
                      ? l10n.generateTestCode
                      : l10n.regenerateTestCode,
                ),
              ),
            ),
            if (busy.value || testing.value)
              WorkspaceProgress(label: l10n.working),
            if (testing.value) ...[
              Text(l10n.waitingForUdpReply),
              OutlinedButton(
                onPressed: () async {
                  final closing = activeSession.value;
                  activeSession.value = null;
                  await closing?.close();
                  if (context.mounted) {
                    session.value = null;
                    failure.value = l10n.cancelledRegenerateTestCode;
                  }
                },
                child: Text(l10n.cancelDirectTest),
              ),
            ],
            if (failure.value != null) DiagnosticError(failure.value!),
            if (active != null)
              for (final notice in active.notices)
                Text(localizeDiagnosticText(l10n, notice)),
          ],
        ),
        if (active != null)
          DiagnosticColumns(
            children: [
              DiagnosticPanel(
                title: l10n.localTestCode,
                children: [
                  SelectableOutput(active.code, maxLines: 5),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: active.code));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.localTestCodeCopied)),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy),
                    label: Text(l10n.copyTestCode),
                  ),
                ],
              ),
              DiagnosticPanel(
                title: l10n.peerTestCode,
                children: [
                  TextField(
                    controller: peer,
                    enabled: !testing.value,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 4096,
                    decoration: InputDecoration(
                      labelText: l10n.pastePeerTestCode,
                    ),
                  ),
                  M3EButton.filled(
                    onPressed: testing.value ? null : () => test(active),
                    child: Text(l10n.startDirectTest),
                  ),
                ],
              ),
            ],
          ),
      ],
      supporting: [
        if (results.value.isNotEmpty)
          DiagnosticPanel(
            title: l10n.bidirectionalUdpResults,
            children: [
              for (final result in results.value)
                ListTile(
                  leading: Icon(
                    result.roundTrip == null
                        ? Icons.hourglass_empty
                        : Icons.check_circle_outline,
                  ),
                  title: Text(
                    '${localizeDiagnosticText(l10n, result.path)} · ${result.endpoint}',
                  ),
                  subtitle: Text(
                    result.roundTrip == null
                        ? l10n.bidirectionalUdpUnverified
                        : '${l10n.bidirectionalUdpVerified} · ${(result.roundTrip!.inMicroseconds / 1000).toStringAsFixed(1)} ms',
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => saveDiagnostic(context, 'directUdp', {
                  'verifiedPaths': results.value
                      .where((result) => result.roundTrip != null)
                      .length,
                  'totalPaths': results.value.length,
                  'paths': [
                    for (final result in results.value)
                      {
                        'path': result.path,
                        'endpoint': result.endpoint,
                        'roundTripMs': result.roundTrip == null
                            ? null
                            : result.roundTrip!.inMicroseconds / 1000,
                      },
                  ],
                }),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: Text(l10n.saveResult),
              ),
            ],
          ),
      ],
    );
  }
}

class TurnPage extends HookWidget {
  const TurnPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final server = useTextEditingController();
    final username = useTextEditingController();
    final password = useTextEditingController();
    final diagnostics = useMemoized(TurnDiagnostics.new);
    useListenable(diagnostics);
    useEffect(() => diagnostics.dispose, [diagnostics]);
    final outcome = diagnostics.results.values.firstOrNull;
    final current = outcome is TurnDiagnosticSuccess ? outcome.report : null;
    final failure = outcome is TurnDiagnosticFailure ? outcome.reason : null;
    final values = {
      if (current != null) ...{
        'serverEndpoint': current.server,
        'relayA': current.firstRelay,
        'relayB': current.secondRelay,
        'status': 'succeeded',
        'roundTripMs': current.roundTrip.inMicroseconds / 1000,
      },
    };

    return WorkspacePanes(
      emptySupporting: l10n.turnLoopbackEvidenceHelp,
      primary: [
        WorkspaceHeader(l10n.udpTurnLoopback),
        DiagnosticPanel(
          title: l10n.turnLoopbackConfiguration,
          children: [
            Text(l10n.turnLoopbackInstructions),
            TextField(
              controller: server,
              enabled: !diagnostics.busy,
              decoration: InputDecoration(
                labelText: l10n.turnServerAddress,
                hintText: 'turn:example.net:3478',
                suffixIcon: ServerPicker(
                  controller: server,
                  kinds: const {NodeKind.turn},
                  enabled: !diagnostics.busy,
                ),
              ),
            ),
            DiagnosticColumns(
              children: [
                TextField(
                  controller: username,
                  enabled: !diagnostics.busy,
                  decoration: InputDecoration(labelText: l10n.username),
                ),
                TextField(
                  controller: password,
                  enabled: !diagnostics.busy,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: l10n.password),
                ),
              ],
            ),
            if (diagnostics.busy) WorkspaceProgress(label: l10n.working),
            if (failure != null) DiagnosticError(failure),
            Align(
              alignment: Alignment.centerLeft,
              child: M3EButton.filled(
                icon: const Icon(Icons.swap_horiz),
                label: Text(l10n.testTurnRelay),
                onPressed: diagnostics.busy
                    ? null
                    : () => diagnostics.run(
                        server.text,
                        username.text.trim(),
                        password.text,
                        transports: const [null],
                        relayTransport: TurnRelayTransport.udp,
                        serverFamily: TurnAddressFamily.auto,
                        relayFamily: TurnAddressFamily.auto,
                      ),
              ),
            ),
          ],
        ),
      ],
      supporting: [
        if (diagnostics.progress.isNotEmpty)
          DiagnosticPanel(
            title: l10n.protocolSteps,
            children: [
              for (final step in diagnostics.progress)
                Text(localizeDiagnosticText(l10n, step)),
            ],
          ),
        if (current != null)
          DiagnosticPanel(
            title: l10n.relayResults,
            children: [
              DiagnosticValues({
                l10n.serverEndpoint: current.server,
                l10n.relayA: current.firstRelay,
                l10n.relayB: current.secondRelay,
                l10n.status: l10n.relaySucceeded,
                l10n.roundTrip:
                    '${(current.roundTrip.inMicroseconds / 1000).toStringAsFixed(1)} ms',
              }),
              OutlinedButton.icon(
                onPressed: () =>
                    saveDiagnostic(context, 'turnLoopback', values),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: Text(l10n.saveResult),
              ),
            ],
          ),
      ],
    );
  }
}
