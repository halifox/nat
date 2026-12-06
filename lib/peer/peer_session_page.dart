import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duo_kit/duo_kit.dart';
import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'ice_probe.dart';
import 'pairing_controller.dart';

const _defaultStun = 'stun:stun.l.google.com:19302';

class PeerSessionPage extends StatefulWidget {
  const PeerSessionPage({
    super.key,
    this.sessionId,
    this.mode,
    this.initialInvite,
    this.initialServer,
    this.section,
  });

  final String? sessionId;
  final String? mode;
  final String? initialInvite;
  final String? initialServer;
  final String? section;

  @override
  State<PeerSessionPage> createState() => _PeerSessionPageState();
}

class _PeerSessionPageState extends State<PeerSessionPage> {
  AppLocalizations get l10n => AppLocalizations.of(context)!;

  final _controller = PairingController();
  late final _server = TextEditingController(text: widget.initialServer);
  final _stun = TextEditingController(text: _defaultStun);
  final _invite = TextEditingController();
  var _method = PairMethod.ice;
  var _policy = IcePathPolicy.automatic;
  late bool _join = widget.mode == 'join' || widget.initialInvite != null;
  String? _inputError;
  bool _stopping = false;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    final incoming = widget.initialInvite;
    if (incoming != null) _invite.text = incoming;
  }

  @override
  void dispose() {
    _controller.dispose();
    _server.dispose();
    _stun.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final value = await showDialog<String>(
      context: context,
      anchorPoint: FoldAnchor.controls.resolvePoint(context),
      builder: (_) => const _InviteScanner(),
    );
    if (value != null && mounted) {
      setState(() {
        _join = true;
        _invite.text = value;
      });
    }
  }

  void _start() {
    var server = _server.text.trim();
    String? invite;
    try {
      if (_join) {
        invite = _invite.text.trim();
        final uri = Uri.tryParse(invite);
        if (uri != null && uri.scheme == 'purenat' && uri.host == 'join') {
          server = uri.queryParameters['server'] ?? '';
          invite = uri.queryParameters['code'] ?? '';
          _method = uri.queryParameters['mode'] == 'udp'
              ? PairMethod.udp
              : PairMethod.ice;
          _policy = IcePathPolicy.values.firstWhere(
            (value) => value.name == uri.queryParameters['policy'],
            orElse: () => IcePathPolicy.automatic,
          );
          _server.text = server;
        }
        if (!RegExp(r'^[A-Za-z0-9-]{4,24}$').hasMatch(invite)) {
          throw FormatException(l10n.enterPairingCode);
        }
      }
      final stun = _stun.text.trim();
      if (stun.isEmpty && _policy != IcePathPolicy.relay) {
        throw FormatException(l10n.enterStunServer);
      }
      setState(() {
        _inputError = null;
        _stopped = false;
      });
      unawaited(
        _controller.start(
          server: server,
          stun: stun.startsWith('stun:') ? stun : 'stun:$stun',
          method: _method,
          policy: _policy,
          invite: invite,
        ),
      );
    } on FormatException catch (error) {
      setState(() => _inputError = error.message);
    }
  }

  Future<void> _stop() async {
    setState(() => _stopping = true);
    try {
      await _controller.stop();
    } finally {
      if (mounted) {
        setState(() {
          _stopping = false;
          _stopped = true;
        });
      }
    }
  }

  String _link(String code) => Uri(
    scheme: 'purenat',
    host: 'join',
    queryParameters: {
      'server': _server.text.trim(),
      'code': code,
      'mode': _method.name,
      'policy': _policy.name,
    },
  ).toString();

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.copied)));
    }
  }

  Widget _configuration() {
    final busy = _controller.busy;
    return WorkspaceSection(
      l10n.pairSessionConfiguration,
      children: [
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(l10n.create)),
            ButtonSegment(value: true, label: Text(l10n.join)),
          ],
          selected: {_join},
          onSelectionChanged: busy
              ? null
              : (selected) => setState(() => _join = selected.single),
        ),
        TextField(
          controller: _server,
          enabled: !busy,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: _join
                ? l10n.signalingAddressForCode
                : l10n.signalingHttpsAddress,
            suffixIcon: ServerPicker(
              kinds: const {NodeKind.signaling},
              controller: _server,
              enabled: !busy,
            ),
          ),
        ),
        if (_join)
          TextField(
            controller: _invite,
            enabled: !busy,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: l10n.pairCodeOrInvitation,
              suffixIcon:
                  Platform.isAndroid || Platform.isIOS || Platform.isMacOS
                  ? IconButton(
                      onPressed: busy ? null : _scan,
                      tooltip: l10n.scanInvitationQr,
                      icon: const Icon(Icons.qr_code_scanner),
                    )
                  : null,
            ),
          ),
        TextField(
          controller: _stun,
          enabled: !busy,
          decoration: InputDecoration(
            labelText: l10n.stunServer,
            suffixIcon: ServerPicker(
              kinds: const {NodeKind.stun, NodeKind.behavior},
              controller: _stun,
              enabled: !busy,
            ),
          ),
        ),
        DropdownButtonFormField<PairMethod>(
          isExpanded: true,
          key: ValueKey(_method),
          initialValue: _method,
          decoration: InputDecoration(labelText: l10n.peerTestMethod),
          items: [
            DropdownMenuItem(
              value: PairMethod.ice,
              child: Text(l10n.iceConnectivity),
            ),
            DropdownMenuItem(
              value: PairMethod.udp,
              child: Text(l10n.coordinatedUdp),
            ),
          ],
          onChanged: busy
              ? null
              : (method) {
                  if (method != null) setState(() => _method = method);
                },
        ),
        if (_method == PairMethod.ice)
          DropdownButtonFormField<IcePathPolicy>(
            isExpanded: true,
            key: ValueKey(_policy),
            initialValue: _policy,
            decoration: InputDecoration(labelText: l10n.pathMode),
            items: [
              DropdownMenuItem(
                value: IcePathPolicy.automatic,
                child: Text(l10n.chooseAutomatically),
              ),
              DropdownMenuItem(
                value: IcePathPolicy.direct,
                child: Text(l10n.directOnly),
              ),
              DropdownMenuItem(
                value: IcePathPolicy.relay,
                child: Text(l10n.relayOnly),
              ),
            ],
            onChanged: busy
                ? null
                : (policy) {
                    if (policy != null) setState(() => _policy = policy);
                  },
          ),
        if (busy) WorkspaceProgress(label: l10n.working),
        M3EButton.filled(
          onPressed: _stopping
              ? null
              : busy
              ? _stop
              : _start,
          child: Text(
            _stopping
                ? l10n.ending
                : busy
                ? l10n.endSession
                : (_join ? l10n.joinSession : l10n.createSession),
          ),
        ),
      ],
    );
  }

  Widget _invitation(String code) => DiagnosticPanel(
    title: l10n.invitePeer,
    children: [
      SelectableOutput(code, style: Theme.of(context).textTheme.headlineSmall),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: () => _copy(code),
            child: Text(l10n.copyShortCode),
          ),
          OutlinedButton(
            onPressed: () => _copy(_link(code)),
            child: Text(l10n.copyInvitationLink),
          ),
          OutlinedButton(
            onPressed: () => showDialog<void>(
              context: context,
              anchorPoint: FoldAnchor.content.resolvePoint(context),
              builder: (context) => AlertDialog(
                title: Text(l10n.invitationQr),
                content: SizedBox(
                  width: 250,
                  height: 250,
                  child: QrImageView(
                    data: _link(code),
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
            ),
            child: Text(l10n.showQr),
          ),
        ],
      ),
    ],
  );

  Map<String, Object?> _iceValues(IceProbe ice) {
    final samples = ice.samples;
    final durations = samples
        .map((sample) => sample.inMicroseconds / 1000)
        .toList();
    var differences = 0.0;
    for (var i = 1; i < durations.length; i++) {
      differences += (durations[i] - durations[i - 1]).abs();
    }
    return {
      'gatheringState': ice.gatheringState,
      'iceConnectionState': ice.connectionState,
      'dataChannelReady': ice.dataReady,
      'sent': ice.sent,
      'received': ice.received,
      'acknowledged': ice.acknowledged,
      'pending': ice.pending,
      'lost': ice.lost,
      'outOfOrder': ice.outOfOrder,
      'verifiedLoadMbitPerSecond': switch (ice.verifiedLoadBitsPerSecond) {
        final double rate => rate / 1000000,
        _ => null,
      },
      'meanRttMs': durations.isEmpty
          ? null
          : durations.reduce((a, b) => a + b) / durations.length,
      'meanRttDifferenceMs': durations.length < 2
          ? null
          : differences / (durations.length - 1),
    };
  }

  List<Widget> _iceDetails(IceProbe ice) {
    final values = _iceValues(ice);
    final encoder = const JsonEncoder.withIndent('  ');
    String label(Map<String, dynamic> pair) {
      final local = pair['local'];
      final remote = pair['remote'];
      final a = local is Map ? local['candidateType'] : null;
      final b = remote is Map ? remote['candidateType'] : null;
      return '${pair['selected'] == true ? l10n.currentPath : pair['state'] ?? l10n.iceCandidatePair} · ${a ?? '—'} → ${b ?? '—'}';
    }

    return [
      DiagnosticPanel(
        title: l10n.iceStatusAndQuality,
        children: [
          DiagnosticValues({
            for (final field in values.entries)
              switch (field.key) {
                'gatheringState' => l10n.gatheringState,
                'iceConnectionState' => l10n.iceConnectionState,
                'dataChannelReady' => l10n.dataChannelReady,
                'sent' => l10n.sent,
                'received' => l10n.received,
                'acknowledged' => l10n.acknowledged,
                'pending' => l10n.pending,
                'lost' => l10n.lost,
                'outOfOrder' => l10n.outOfOrder,
                'verifiedLoadMbitPerSecond' => l10n.verifiedLoadMbitPerSecond,
                'meanRttMs' => l10n.meanRttMs,
                'meanRttDifferenceMs' => l10n.meanRttDifferenceMs,
                _ => field.key,
              }: switch (field.value) {
                true => l10n.answerYes,
                false => l10n.answerNo,
                final double number => number.toStringAsFixed(2),
                _ => field.value,
              },
          }),
          if (ice.dataError case final String error) DiagnosticError(error),
          Wrap(
            spacing: 8,
            children: [
              if (_controller.busy && _controller.joined)
                OutlinedButton(
                  onPressed: _controller.restartIce,
                  child: Text(l10n.gatherIceCandidatesAgain),
                ),
              if (ice.dataReady)
                OutlinedButton(
                  onPressed: ice.loadRunning
                      ? null
                      : () => unawaited(ice.sampleLoad()),
                  child: Text(
                    ice.loadRunning
                        ? l10n.measuring256Kib
                        : l10n.sampleThroughput,
                  ),
                ),
              OutlinedButton(
                onPressed: () => saveDiagnostic(context, 'icePair', {
                  ...values,
                  l10n.iceCandidatePair: ice.candidatePairs,
                  'events': [
                    for (final event in _controller.events)
                      {
                        'time': event.time.toUtc().toIso8601String(),
                        'code': event.code,
                      },
                  ],
                }),
                child: Text(l10n.saveResult),
              ),
            ],
          ),
        ],
      ),
      DiagnosticPanel(
        title: l10n.iceCandidatePairs,
        children: [
          Text(l10n.iceCandidatePairHelp),
          if (ice.candidatePairs.isEmpty) Text(l10n.icePairStatsUnavailable),
          for (final pair in ice.candidatePairs)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(label(pair)),
              children: [SelectableOutput(encoder.convert(pair))],
            ),
        ],
      ),
      DiagnosticColumns(
        children: [
          _candidatePanel(l10n.localCandidates, ice.localCandidates),
          _candidatePanel(l10n.remoteCandidates, ice.remoteCandidates),
        ],
      ),
    ];
  }

  Widget _candidatePanel(String label, List<String> candidates) =>
      DiagnosticPanel(
        title: label,
        children: [
          if (candidates.isEmpty) Text(l10n.noCandidatesYet),
          for (final candidate in candidates) SelectableOutput(candidate),
        ],
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final code = _controller.session?.code;
      final ice = _controller.ice;
      final udp = _controller.udpResults;
      final values = {
        for (final (index, result) in udp.indexed)
          '${index + 1}. ${localizeDiagnosticText(l10n, result.path)} · ${result.endpoint}':
              result.roundTrip == null
              ? l10n.notConfirmed
              : '${l10n.bidirectionalUdpVerified} · ${result.roundTrip!.inMilliseconds} ms',
      };
      final verified =
          (ice?.acknowledged ?? 0) > 0 ||
          udp.any((path) => path.roundTrip != null);
      final status = switch ((
        verified,
        _stopping,
        _stopped,
        _inputError ?? _controller.error,
        _controller.busy,
        _controller.joined,
        code != null,
      )) {
        (_, true, _, _, _, _, _) => l10n.endingSession,
        (_, _, true, _, _, _, _) => l10n.sessionEnded,
        (true, _, _, _, _, _, _) => l10n.roundTripVerified,
        (_, _, _, final String _, _, _, _) => l10n.connectionIncomplete,
        (_, _, _, _, true, true, _) => l10n.verifyingPath,
        (_, _, _, _, true, _, true) => l10n.waitingForPeer,
        (_, _, _, _, true, _, _) => l10n.connectingToSignaling,
        _ => l10n.waitingToStart,
      };
      return WorkspacePanes(
        primary: [
          WorkspaceHeader(
            _join ? l10n.joinTwoPeerTest : l10n.createTwoPeerTest,
          ),
          if (widget.sessionId != null && _controller.session == null)
            Text(l10n.peerSessionCredentialHelp),
          _configuration(),
          if (_inputError case final String error) DiagnosticError(error),
          if (_controller.error case final String error) DiagnosticError(error),
        ],
        supporting: [
          Semantics(
            liveRegion: true,
            child: WorkspaceSection(
              l10n.connectionState,
              children: [
                Text(status, style: Theme.of(context).textTheme.titleMedium),
                if (!verified) Text(l10n.waitingForMatchingAcknowledgment),
              ],
            ),
          ),
          if (code != null && _controller.busy && !_controller.joined)
            _invitation(code),
          if (ice != null) ..._iceDetails(ice),
          if (udp.isNotEmpty)
            DiagnosticPanel(
              title: l10n.directConnectionResults,
              children: [
                DiagnosticValues(values),
                OutlinedButton(
                  onPressed: () => saveDiagnostic(context, 'coordinatedUdp', {
                    'verifiedPaths': udp
                        .where((path) => path.roundTrip != null)
                        .length,
                    'totalPaths': udp.length,
                    'paths': [
                      for (final result in udp)
                        {
                          'path': result.path,
                          'endpoint': result.endpoint,
                          'roundTripMs': result.roundTrip?.inMilliseconds,
                        },
                    ],
                  }),
                  child: Text(l10n.saveResult),
                ),
              ],
            ),
          if (_controller.events.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(l10n.eventTimeline),
              children: [
                SelectableOutput(
                  _controller.events
                      .map(
                        (event) =>
                            '${TimeOfDay.fromDateTime(event.time).format(context)}  ${_eventLabel(l10n, event.code)}',
                      )
                      .join('\n'),
                ),
              ],
            ),
        ],
      );
    },
  );
}

class _InviteScanner extends StatefulWidget {
  const _InviteScanner();

  @override
  State<_InviteScanner> createState() => _InviteScannerState();
}

class _InviteScannerState extends State<_InviteScanner> {
  AppLocalizations get l10n => AppLocalizations.of(context)!;

  bool _selected = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(l10n.scanInvitationQr),
    content: SizedBox(
      width: 320,
      height: 320,
      child: MobileScanner(
        errorBuilder: (context, error) =>
            Center(child: Text(l10n.cameraUnavailable)),
        onDetect: (capture) {
          if (_selected) return;
          for (final barcode in capture.barcodes) {
            final value = barcode.rawValue;
            if (value != null && value.startsWith('purenat://join?')) {
              _selected = true;
              Navigator.pop(context, value);
              return;
            }
          }
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(l10n.cancel),
      ),
    ],
  );
}

String _eventLabel(AppLocalizations l10n, String code) => switch (code) {
  'sessionCreated' => l10n.sessionCreated,
  'sessionJoined' => l10n.sessionJoined,
  'turnUnavailable' => l10n.turnUnavailable,
  'pairInterrupted' => l10n.pairInterrupted,
  'devicesPaired' => l10n.devicesPaired,
  'pairSessionEnded' => l10n.pairSessionEnded,
  'coordinatedUdpStarted' => l10n.coordinatedUdpStarted,
  'coordinatedUdpEnded' => l10n.coordinatedUdpEnded,
  'pairSessionExpired' => l10n.pairSessionExpired,
  'iceRestartRequested' => l10n.iceRestartRequested,
  'iceStatisticsUnavailable' => l10n.iceStatisticsUnavailable,
  'gatheringAfterAddressChange' => l10n.gatheringAfterAddressChange,
  'signalingRestored' => l10n.signalingRestored,
  'signalingRetrying' => l10n.signalingRetrying,
  'udpCleanupIncomplete' => l10n.udpCleanupIncomplete,
  'iceCleanupIncomplete' => l10n.iceCleanupIncomplete,
  _ => localizeDiagnosticText(l10n, code),
};
