import 'package:nat_tester/l10n/app_localizations.dart';
import 'dart:async';
import 'dart:io';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

import 'controlled_probe.dart';
import 'inbound_pair.dart';

class InboundPairPage extends StatefulWidget {
  const InboundPairPage({super.key});

  @override
  State<InboundPairPage> createState() => _InboundPairPageState();
}

class _InboundPairPageState extends State<InboundPairPage> {
  AppLocalizations get l10n => AppLocalizations.of(context)!;

  final _bindAddress = TextEditingController();
  final _bindPort = TextEditingController(text: '0');
  final _externalAddress = TextEditingController();
  final _externalPort = TextEditingController();
  final _invite = TextEditingController();
  ProbeTransport _transport = ProbeTransport.tcp;
  InboundListener? _listener;
  InboundInvite? _verifiedInvite;
  InboundObservation? _result;
  VoidCallback? _cancelConnection;
  Timer? _countdown;
  bool _joining = false;
  bool _busy = false;
  int _operation = 0;
  String? _error;

  bool _isCurrent(int operation) => mounted && _operation == operation;

  int get _remaining {
    final expires = _listener?.invite.expiresAt;
    if (expires == null) return 0;
    return expires.difference(DateTime.now()).inSeconds.clamp(0, 120);
  }

  void _begin() {
    setState(() {
      _busy = true;
      _result = null;
      _verifiedInvite = null;
      _error = null;
      _listener = null;
    });
  }

  Future<void> _listen() async {
    final operation = ++_operation;
    _begin();
    InboundListener? opened;
    try {
      final bindText = _bindAddress.text.trim();
      final bindAddress = InternetAddress.tryParse(bindText);
      final bindPort = int.tryParse(_bindPort.text.trim());
      final externalText = _externalPort.text.trim();
      final externalPort = int.tryParse(externalText);
      if ((bindText.isNotEmpty && bindAddress == null) ||
          bindPort == null ||
          bindPort < 0 ||
          bindPort > 65535 ||
          (externalText.isNotEmpty &&
              (externalPort == null ||
                  externalPort < 1 ||
                  externalPort > 65535))) {
        throw FormatException(l10n.checkInboundPorts);
      }
      final address = InboundInvite.parseAdvertisedAddress(
        _externalAddress.text,
      );
      final listener = await InboundListener.open(
        transport: _transport,
        advertisedAddress: address,
        advertisedPort: externalPort,
        bindAddress: bindAddress,
        bindPort: bindPort,
      );
      opened = listener;
      if (!_isCurrent(operation)) return;
      setState(() => _listener = listener);
      _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_isCurrent(operation)) setState(() {});
      });
      final result = await listener.observation;
      if (_isCurrent(operation)) {
        setState(() {
          _result = result;
          if (result == null) {
            _error = l10n.inboundInviteExpired;
          }
        });
      }
    } catch (failure) {
      if (_isCurrent(operation)) setState(() => _error = failure.toString());
    } finally {
      await opened?.close();
      if (_isCurrent(operation)) {
        _countdown?.cancel();
        setState(() => _busy = false);
      }
    }
  }

  void _previewInvite() {
    try {
      final preview = InboundInvite.parse(_invite.text);
      setState(() {
        _verifiedInvite = preview;
        _result = null;
        _error = null;
      });
    } catch (failure) {
      setState(() {
        _verifiedInvite = null;
        _error = failure.toString();
      });
    }
  }

  Future<void> _connect(InboundInvite preview) async {
    final operation = ++_operation;
    _begin();
    setState(() => _verifiedInvite = preview);
    try {
      final result = await verifyInboundInvite(
        preview,
        onCancel: (close) {
          if (_isCurrent(operation)) {
            _cancelConnection = close;
          } else {
            close();
          }
        },
      );
      if (_isCurrent(operation)) {
        setState(() {
          _result = result;
          if (result == null) _error = l10n.inboundReceiptMissing;
        });
      }
    } catch (failure) {
      if (_isCurrent(operation)) setState(() => _error = failure.toString());
    } finally {
      if (_isCurrent(operation)) {
        _cancelConnection = null;
        setState(() => _busy = false);
      }
    }
  }

  void _release() {
    _operation++;
    _countdown?.cancel();
    _cancelConnection?.call();
    _cancelConnection = null;
    unawaited(_listener?.close());
  }

  void _cancel() {
    _release();
    setState(() {
      _busy = false;
      _error = l10n.inboundCancelled;
    });
  }

  @override
  void dispose() {
    _release();
    _bindAddress.dispose();
    _bindPort.dispose();
    _externalAddress.dispose();
    _externalPort.dispose();
    _invite.dispose();
    super.dispose();
  }

  Widget _listenerFields() => DiagnosticPanel(
    title: l10n.listeningDevice,
    children: [
      Text(l10n.inboundListenerHelp),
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
                if (value != null) setState(() => _transport = value);
              },
      ),
      TextField(
        controller: _bindAddress,
        enabled: !_busy,
        decoration: InputDecoration(labelText: l10n.listenerIpWildcard),
      ),
      TextField(
        controller: _bindPort,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: l10n.listenerPortAuto),
      ),
      TextField(
        controller: _externalAddress,
        enabled: !_busy,
        decoration: InputDecoration(labelText: l10n.peerReachableIp),
      ),
      TextField(
        controller: _externalPort,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: l10n.externalPortDefault),
      ),
      M3EButton.filled(
        onPressed: _busy ? _cancel : () => unawaited(_listen()),
        child: Text(_busy ? l10n.stopListening : l10n.startListening),
      ),
    ],
  );

  Widget _joiningFields() {
    final preview = _verifiedInvite;
    return DiagnosticPanel(
      title: l10n.verifyingDevice,
      children: [
        Text(l10n.inboundVerifierHelp),
        TextField(
          controller: _invite,
          enabled: !_busy,
          autocorrect: false,
          decoration: InputDecoration(labelText: l10n.inboundInvite),
          onChanged: (_) => setState(() {
            _verifiedInvite = null;
            _result = null;
            _error = null;
          }),
        ),
        if (preview != null)
          DiagnosticValues({
            l10n.targetEndpoint: preview.endpoint,
            l10n.transport: preview.transport.name.toUpperCase(),
            l10n.inviteExpiresAt: preview.expiresAt.toLocal().toString(),
          }),
        M3EButton.filled(
          onPressed: _busy
              ? _cancel
              : preview == null
              ? _previewInvite
              : () => unawaited(_connect(preview)),
          child: Text(
            _busy
                ? l10n.cancelVerification
                : preview == null
                ? l10n.parseInviteCode
                : l10n.verifyInboundConnection,
          ),
        ),
      ],
    );
  }

  Future<void> _copyInvite(InboundListener listener) async {
    await Clipboard.setData(ClipboardData(text: listener.invite.encode()));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.inboundInviteCopied)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final listener = _listener;
    final result = _result;
    final resultValues = <String, Object?>{
      'role': _joining ? 'verifier' : 'listener',
      'transport':
          (_joining ? _verifiedInvite?.transport : listener?.invite.transport)
              ?.name
              .toUpperCase(),
      'localEndpoint': listener?.localEndpoint,
      'targetEndpoint': (listener?.invite ?? _verifiedInvite)?.endpoint,
      'peerEndpoint': result?.endpoint,
      'verifiedAt': result?.at.toUtc().toIso8601String(),
      'elapsedMs': result?.elapsed?.inMilliseconds,
      'status': _joining ? 'receiptVerified' : 'requestVerified',
    };
    return WorkspacePanes(
      primary: [
        WorkspaceHeader(l10n.inboundPair, description: l10n.inboundPairHelp),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(l10n.listeningDevice)),
            ButtonSegment(value: true, label: Text(l10n.verifyingDevice)),
          ],
          selected: {_joining},
          onSelectionChanged: _busy
              ? null
              : (value) => setState(() {
                  _joining = value.single;
                  _result = null;
                  _listener = null;
                  _verifiedInvite = null;
                  _error = null;
                }),
        ),
        if (_joining) _joiningFields() else _listenerFields(),
      ],
      emptySupporting: l10n.probeResultsPlaceholder,
      supporting: [
        if (_busy && listener != null)
          DiagnosticPanel(
            title: l10n.waitingForInboundVerification,
            children: [
              DiagnosticValues({
                l10n.actualListeningEndpoint: listener.localEndpoint,
                l10n.inviteEndpoint: listener.invite.endpoint,
                l10n.inviteRemaining: '$_remaining s',
              }),
              OutlinedButton(
                onPressed: () => unawaited(_copyInvite(listener)),
                child: Text(l10n.copyOneTimeInvite),
              ),
            ],
          ),
        if (_busy) WorkspaceProgress(label: l10n.working),
        if (_error case final String error) DiagnosticError(error),
        if (result != null)
          DiagnosticPanel(
            title: l10n.inboundEvidence,
            children: [
              DiagnosticValues({
                l10n.peerRole: _joining
                    ? l10n.verifyingDevice
                    : l10n.listeningDevice,
                l10n.transport: resultValues['transport'],
                l10n.listeningEndpoint: resultValues['localEndpoint'],
                l10n.targetEndpoint: resultValues['targetEndpoint'],
                l10n.observedPeer: resultValues['peerEndpoint'],
                l10n.verifiedAt: resultValues['verifiedAt'],
                l10n.inboundElapsed: resultValues['elapsedMs'],
                l10n.status: _joining
                    ? l10n.matchingReceipt
                    : l10n.matchingRequest,
              }),
              OutlinedButton(
                onPressed: () =>
                    saveDiagnostic(context, 'inboundPair', resultValues),
                child: Text(l10n.saveResult),
              ),
            ],
          ),
      ],
    );
  }
}
