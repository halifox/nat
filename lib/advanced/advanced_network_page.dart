import 'package:nat_tester/diagnostics/diagnostic_token.dart';
import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'gateway_trial.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

import 'gateway_mapping.dart';
import 'network_evidence.dart';
import 'upnp_gateway.dart';

enum AdvancedNetworkMode {
  interfaces('网络接口'),
  dualStack('IPv4／IPv6 与 DNS64'),
  topology('NAT 拓扑线索'),
  portAllocation('端口分配与映射'),
  lifetime('UDP 映射寿命'),
  hairpin('NAT 回环'),
  gatewayMapping('网关临时端口映射');

  const AdvancedNetworkMode(this.label);
  final String label;
}

class AdvancedNetworkPage extends StatefulWidget {
  const AdvancedNetworkPage({
    this.mode = AdvancedNetworkMode.interfaces,
    super.key,
  });

  final AdvancedNetworkMode mode;

  @override
  State<AdvancedNetworkPage> createState() => _AdvancedNetworkPageState();
}

class _AdvancedNetworkPageState extends State<AdvancedNetworkPage> {
  final _server = TextEditingController(text: defaultStunServer);
  final _alternate = TextEditingController();
  final _source = TextEditingController();
  final _port = TextEditingController(text: '0');
  final _gateway = TextEditingController();
  final _wan = TextEditingController();
  final _https = TextEditingController();
  final _limit = TextEditingController(text: '60');
  final _gatewayResult = Completer<void>();
  List<InterfaceObservation>? _before;
  Map<String, Object?>? _result;
  String? _error;
  final List<String> _logs = [];
  bool _running = false;
  bool _saving = false;
  GatewayProtocol _gatewayProtocol = GatewayProtocol.pcp;
  MappedTransport _transport = MappedTransport.udp;
  InternetAddressType _family = InternetAddressType.any;

  AdvancedNetworkMode get _mode => widget.mode;

  @override
  void dispose() {
    if (!_gatewayResult.isCompleted) _gatewayResult.complete();
    for (final controller in [
      _server,
      _alternate,
      _source,
      _port,
      _gateway,
      _wan,
      _https,
      _limit,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final result = _result;
    return WorkspacePanes(
      emptySupporting: l10n.runForEvidence,
      primary: [
        WorkspaceHeader(
          switch (_mode) {
            AdvancedNetworkMode.interfaces => l10n.networkInterfaces,
            AdvancedNetworkMode.dualStack => l10n.dualStackAndTranslation,
            AdvancedNetworkMode.topology => l10n.natTopology,
            AdvancedNetworkMode.portAllocation => l10n.portAllocation,
            AdvancedNetworkMode.lifetime => l10n.udpMappingLifetime,
            AdvancedNetworkMode.hairpin => l10n.natHairpin,
            AdvancedNetworkMode.gatewayMapping => l10n.gatewayTemporaryMapping,
          },
          description: switch (_mode) {
            AdvancedNetworkMode.interfaces => l10n.interfaceDescription,
            AdvancedNetworkMode.dualStack => l10n.dualStackDescription,
            AdvancedNetworkMode.topology => l10n.topologyDescription,
            AdvancedNetworkMode.portAllocation =>
              l10n.portAllocationDescription,
            AdvancedNetworkMode.lifetime => l10n.lifetimeDescription,
            AdvancedNetworkMode.hairpin => l10n.hairpinDescription,
            AdvancedNetworkMode.gatewayMapping => l10n.gatewayDescription,
          },
        ),
        DiagnosticPanel(
          title: l10n.testConfiguration,
          children: [
            ..._controls(l10n),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                M3EButton.filled(
                  onPressed: _running ? null : () => _run(),
                  child: Text(switch (_mode) {
                    AdvancedNetworkMode.interfaces =>
                      l10n.readNetworkInterfaces,
                    AdvancedNetworkMode.gatewayMapping =>
                      l10n.requestTemporaryMapping,
                    _ => l10n.startTest,
                  }),
                ),
                if (_mode == AdvancedNetworkMode.gatewayMapping)
                  M3EButton.outlined(
                    onPressed: _running ? null : () => _run(gatewayCheck: true),
                    child: Text(l10n.checkProtocolSupport),
                  ),
                if (_running && _activeStop != null)
                  M3EButton.outlined(
                    onPressed: () {
                      final stop = _activeStop;
                      if (stop != null && !stop.isCompleted) stop.complete();
                    },
                    child: Text(l10n.stopAndRemoveMapping),
                  ),
              ],
            ),
            if (_running) WorkspaceProgress(label: l10n.working),
            if (_error case final error?) DiagnosticError(error),
          ],
        ),
      ],
      supporting: [
        if (result != null)
          DiagnosticPanel(
            title: l10n.observations,
            children: [
              DiagnosticValues({
                for (final entry in result.entries)
                  if (entry.value is! List && entry.value is! Map)
                    switch (entry.key) {
                      'startedAt' => l10n.startedAt,
                      'finishedAt' => l10n.finishedAt,
                      'interfaceAddressesChanged' =>
                        l10n.interfaceSnapshotChanged,
                      _ => _advancedField(l10n, entry.key),
                    }: _advancedValue(
                      l10n,
                      entry.value,
                    ),
                if (result['interfaceAddressesChanged'] == true)
                  l10n.interpretationLimit: l10n.interfaceChangeNotice,
              }),
              ExpansionTile(
                initiallyExpanded: _mode == AdvancedNetworkMode.interfaces,
                title: Text(l10n.fullEvidence),
                maintainState: true,
                children: [
                  SelectableOutput(
                    const JsonEncoder.withIndent('  ').convert(
                      _mode == AdvancedNetworkMode.interfaces
                          ? {'interfaces': result['interfaces']}
                          : result,
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _running || _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          try {
                            await saveDiagnostic(
                              context,
                              'advanced.${_mode.name}',
                              result,
                            );
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                  icon: const Icon(Icons.save_outlined),
                  label: Text(l10n.saveToHistory),
                ),
              ),
            ],
          ),
        if (_logs.isNotEmpty)
          DiagnosticPanel(
            title: l10n.eventLog,
            children: [
              SelectableOutput(
                _logs
                    .map((entry) => diagnosticEvidenceLabel(l10n, entry))
                    .join('\n'),
              ),
            ],
          ),
      ],
    );
  }

  List<Widget> _controls(AppLocalizations l10n) {
    if (_mode == AdvancedNetworkMode.interfaces) {
      return [Text(l10n.interfaceInstructions)];
    }
    if (_mode == AdvancedNetworkMode.gatewayMapping) {
      return [
        _field(_gateway, l10n.localGatewayIpv4),
        _field(_source, l10n.localInterfaceIpv4),
        DropdownButtonFormField<GatewayProtocol>(
          isExpanded: true,
          initialValue: _gatewayProtocol,
          decoration: InputDecoration(labelText: l10n.gatewayProtocol),
          onChanged: _running
              ? null
              : (value) => setState(() => _gatewayProtocol = value!),
          items: const [
            DropdownMenuItem(value: GatewayProtocol.pcp, child: Text('PCP')),
            DropdownMenuItem(
              value: GatewayProtocol.natPmp,
              child: Text('NAT-PMP'),
            ),
            DropdownMenuItem(
              value: GatewayProtocol.upnp,
              child: Text('UPnP IGD'),
            ),
          ],
        ),
        DropdownButtonFormField<MappedTransport>(
          isExpanded: true,
          initialValue: _transport,
          decoration: InputDecoration(labelText: l10n.listenerProtocol),
          onChanged: _running
              ? null
              : (value) => setState(() => _transport = value!),
          items: [
            for (final transport in MappedTransport.values)
              DropdownMenuItem(
                value: transport,
                child: Text(transport.name.toUpperCase()),
              ),
          ],
        ),
        Text(l10n.gatewayTrialInstructions),
      ];
    }
    return [
      _field(
        _server,
        l10n.udpStunServer,
        nodes: {NodeKind.stun, NodeKind.behavior},
      ),
      if (_mode == AdvancedNetworkMode.dualStack)
        _field(_alternate, l10n.aOnlyStunHost),
      if (_mode == AdvancedNetworkMode.portAllocation)
        _field(_alternate, l10n.secondStunServer),
      if (_mode != AdvancedNetworkMode.dualStack) ...[
        _field(_source, l10n.localSourceIp),
        if (_mode != AdvancedNetworkMode.topology) ...[
          DropdownButtonFormField<InternetAddressType>(
            isExpanded: true,
            initialValue: _family,
            decoration: InputDecoration(labelText: l10n.addressFamily),
            onChanged: _running
                ? null
                : (value) => setState(() => _family = value!),
            items: [
              for (final family in [
                InternetAddressType.any,
                InternetAddressType.IPv4,
                InternetAddressType.IPv6,
              ])
                DropdownMenuItem(
                  value: family,
                  child: Text(
                    family == InternetAddressType.any
                        ? l10n.automatic
                        : family.name,
                  ),
                ),
            ],
          ),
          _field(_port, l10n.localUdpPort, number: true),
        ],
      ],
      if (_mode == AdvancedNetworkMode.topology) ...[
        _field(_gateway, l10n.gatewayNatPmp),
        _field(_wan, l10n.gatewayWanAddress),
        _field(_https, l10n.publicIpService),
      ],
      if (_mode == AdvancedNetworkMode.lifetime) ...[
        _field(_limit, l10n.maxIdleTestSeconds, number: true),
        Text(l10n.lifetimeInstructions),
      ],
      if (_mode == AdvancedNetworkMode.hairpin) Text(l10n.hairpinInstructions),
    ];
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool number = false,
    Set<NodeKind> nodes = const {},
  }) => TextField(
    controller: controller,
    enabled: !_running,
    keyboardType: number ? TextInputType.number : TextInputType.url,
    autocorrect: false,
    decoration: InputDecoration(
      labelText: label,
      suffixIcon: nodes.isEmpty
          ? null
          : ServerPicker(
              kinds: nodes,
              controller: controller,
              enabled: !_running,
            ),
    ),
  );

  Completer<void>? _activeStop;

  Future<void> _run({bool gatewayCheck = false}) async {
    setState(() {
      _running = true;
      _error = null;
      _result = null;
      _logs.clear();
    });
    final startedAt = DateTime.now();
    Timer? monitor;
    try {
      final before = await interfaceSnapshot();
      if (!mounted) return;
      var changedDuringRun = false;
      var checkingInterfaces = false;
      if (_mode != AdvancedNetworkMode.interfaces) {
        monitor = Timer.periodic(const Duration(seconds: 2), (timer) async {
          if (!mounted) {
            timer.cancel();
            return;
          }
          if (checkingInterfaces || changedDuringRun) return;
          checkingInterfaces = true;
          try {
            final changed = await interfaceChangedSince(before);
            if (changed == true && timer.isActive) {
              changedDuringRun = true;
              _log('diagnostic.interfacesChangedDuringRun');
            }
          } finally {
            checkingInterfaces = false;
          }
        });
      }
      final values = await _observe(before, gatewayCheck);
      final baseline = _mode == AdvancedNetworkMode.interfaces
          ? _before
          : before;
      final changedAtEnd = baseline == null
          ? null
          : await interfaceChangedSince(baseline);
      final changed = changedDuringRun ? true : changedAtEnd;
      if (!mounted) return;
      setState(() {
        _before = before;
        _result = {
          ...values,
          'startedAt': startedAt.toIso8601String(),
          'finishedAt': DateTime.now().toIso8601String(),
          'interfaceAddressesChanged': changed,
        };
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      monitor?.cancel();
      if (mounted) setState(() => _running = false);
    }
  }

  Future<Map<String, Object?>> _observe(
    List<InterfaceObservation> interfaces,
    bool gatewayCheck,
  ) async {
    final source = _parseAddress(_source.text);
    switch (_mode) {
      case AdvancedNetworkMode.interfaces:
        return {
          'interfaces': [for (final entry in interfaces) entry.toJson()],
        };
      case AdvancedNetworkMode.dualStack:
        return checkDualStack(
          server: _server.text,
          nat64StunHost: ValueFormatters.optionalText(_alternate.text),
        );
      case AdvancedNetworkMode.portAllocation:
        if (_alternate.text.trim().isEmpty) {
          throw const FormatException('diagnostic.secondStunServerRequired');
        }
        return comparePortAllocation(
          first: _server.text,
          second: _alternate.text,
          source: source,
          family: _family,
          sourcePort: _sourcePort(),
        );
      case AdvancedNetworkMode.topology:
        _parseAddress(_gateway.text);
        _parseAddress(_wan.text);
        return compareTopology(
          server: _server.text,
          source: source,
          gatewayText: _gateway.text,
          gatewayWanText: _wan.text,
          httpsObservation: _https.text.trim().isEmpty
              ? null
              : Uri.parse(_https.text.trim()),
        );
      case AdvancedNetworkMode.lifetime:
      case AdvancedNetworkMode.hairpin:
        return _observeExistingDetector(source);
      case AdvancedNetworkMode.gatewayMapping:
        final gateway = _parseAddress(_gateway.text);
        if (gateway == null ||
            source == null ||
            !interfaces.any(
              (interface) => interface.addresses.contains(source),
            )) {
          throw const FormatException('diagnostic.gatewayAndLocalIpv4Required');
        }
        if (gatewayCheck) return _checkGateway(gateway, source);
        return _gatewayTrial(gateway, source);
    }
  }

  Future<Map<String, Object?>> _observeExistingDetector(
    InternetAddress? source,
  ) async {
    final lifetime = _mode == AdvancedNetworkMode.lifetime;
    final limit = lifetime
        ? Duration(
            seconds: RangeError.checkValueInInterval(
              ValueFormatters.parseInt(
                _limit.text,
                fieldName: 'diagnostic.maxIdleSeconds',
              ),
              1,
              120,
            ),
          )
        : const Duration(seconds: 1);
    final report =
        await NatDetector.fromUri(
          _server.text,
          localIp: source?.address,
          addressType: _family == InternetAddressType.any ? null : _family,
          localPort: _sourcePort(),
          initialBindingLifetimeProbe: lifetime
              ? const Duration(seconds: 1)
              : const Duration(milliseconds: 300),
          maxBindingLifetimeProbe: limit,
          bindingLifetimePrecision: lifetime
              ? const Duration(seconds: 1)
              : const Duration(milliseconds: 200),
          onLog: _log,
        ).detect(
          scope: lifetime
              ? NatProbeScope.bindingLifetime
              : NatProbeScope.hairpin,
        );
    return {
      'serverEndpoint': report.serverEndpoint,
      'localEndpoint': report.localAddress,
      'mappedEndpoint': report.mappedAddress,
      if (lifetime) ...{
        'confirmedIdleSeconds':
            report.bindingLifetimeEstimate?.inMilliseconds == null
            ? null
            : report.bindingLifetimeEstimate!.inMilliseconds / 1000,
        'maxIdleSeconds': limit.inSeconds,
        'RESPONSE-PORT': report.serverCapabilities.responsePort.name,
      } else
        'localHairpin': report.hairpinning.name,
      'observations': report.warnings,
      'evidenceLog': List<String>.of(_logs),
    };
  }

  Future<Map<String, Object?>> _checkGateway(
    InternetAddress gateway,
    InternetAddress source,
  ) async {
    final evidence = switch (_gatewayProtocol) {
      GatewayProtocol.pcp => await () async {
        await checkPcpGateway(gateway, source);
        return 'pcpAnnounceAccepted';
      }(),
      GatewayProtocol.natPmp => (await natPmpExternalAddress(
        gateway,
        source: source,
      )).address,
      GatewayProtocol.upnp => await () async {
        final discovered = await UpnpGateway.discover(
          gateway: gateway,
          source: source,
        );
        return (await discovered.externalAddress()).address;
      }(),
    };
    return {
      'gateway': gateway.address,
      'protocol': _gatewayProtocol.name,
      'responseEvidence': evidence,
    };
  }

  Future<Map<String, Object?>> _gatewayTrial(
    InternetAddress gateway,
    InternetAddress source,
  ) async {
    final stop = Completer<void>();
    _activeStop = stop;
    try {
      return await runGatewayTrial(
        gateway: gateway,
        source: source,
        transport: _transport,
        protocol: _gatewayProtocol,
        stop: stop,
        disposed: _gatewayResult,
        onLog: _log,
      );
    } finally {
      _activeStop = null;
    }
  }

  int _sourcePort() => RangeError.checkValueInInterval(
    ValueFormatters.parseInt(_port.text, fieldName: 'diagnostic.localUdpPort'),
    0,
    65535,
  );

  InternetAddress? _parseAddress(String value) {
    if (value.trim().isEmpty) return null;
    return InternetAddress.tryParse(value.trim()) ??
        (throw FormatException(diagnosticToken('invalidIpAddress', [value])));
  }

  void _log(String message) {
    if (!mounted) return;
    setState(() {
      if (_logs.length >= 200) _logs.removeAt(0);
      _logs.add(message);
    });
  }
}

String _advancedField(AppLocalizations l10n, String key) => switch (key) {
  'nat64UdpControl' => l10n.nat64UdpControl,
  'localPort' => l10n.localPort,
  'synthesizedPrefixes' => l10n.synthesizedPrefixes,
  'conclusion' => l10n.conclusion,
  'details' => l10n.details,
  'localUdpPort' => l10n.localUdpPort,
  'explicitSource' => l10n.explicitSource,
  'firstExternalPortPreserved' => l10n.firstExternalPortPreserved,
  'samples' => l10n.samples,
  'localEndpoint' => l10n.localEndpoint,
  'stunEndpoint' => l10n.stunEndpoint,
  'stunMappedEndpoint' => l10n.stunMappedEndpoint,
  'gatewayWan' => l10n.gatewayWan,
  'wanSource' => l10n.wanSource,
  'wanQueryError' => l10n.wanQueryError,
  'independentHttpsObservation' => l10n.independentHttpsObservation,
  'gateway' => l10n.gateway,
  'protocol' => l10n.protocol,
  'transport' => l10n.transport,
  'externalAddress' => l10n.externalAddress,
  'mappedPort' => l10n.mappedPort,
  'listeningPort' => l10n.listeningPort,
  'leaseSeconds' => l10n.leaseSeconds,
  'externalReachability' => l10n.externalReachability,
  'cleanup' => l10n.cleanup,
  'serverEndpoint' => l10n.serverEndpoint,
  'mappedEndpoint' => l10n.mappedEndpoint,
  'confirmedIdleSeconds' => l10n.confirmedIdleSeconds,
  'maxIdleSeconds' => l10n.maxIdleSeconds,
  'localHairpin' => l10n.localHairpin,
  'observations' => l10n.observations,
  'evidenceLog' => l10n.evidenceLog,
  'responseEvidence' => l10n.responseEvidence,
  _ => key,
};

Object? _advancedValue(AppLocalizations l10n, Object? value) => switch (value) {
  'noDns64Pair' => l10n.noDns64Pair,
  'dns64Observed' => l10n.dns64Observed,
  'dns64Inconclusive' => l10n.dns64Inconclusive,
  'requiresAOnlyStun' => l10n.requiresAOnlyStun,
  'noMatchingSynthesizedIpv6' => l10n.noMatchingSynthesizedIpv6,
  'insufficientMappingReplies' => l10n.insufficientMappingReplies,
  'sameStunDestination' => l10n.sameStunDestination,
  'unstableMapping' => l10n.unstableMapping,
  'endpointDependentMapping' => l10n.endpointDependentMapping,
  'sameMappingForDestinations' => l10n.sameMappingForDestinations,
  'manualInput' => l10n.manualInput,
  'gatewayNatPmpSource' => l10n.gatewayNatPmpSource,
  'missingGatewayWan' => l10n.missingGatewayWan,
  'missingStunMapping' => l10n.missingStunMapping,
  'wanAndStunFamilyMismatch' => l10n.wanAndStunFamilyMismatch,
  'gatewayMatchesStun' => l10n.gatewayMatchesStun,
  'cgnatEvidence' => l10n.cgnatEvidence,
  'upstreamNatEvidence' => l10n.upstreamNatEvidence,
  'wanAndStunDiffer' => l10n.wanAndStunDiffer,
  'invalidHttpsObservationUrl' => l10n.invalidHttpsObservationUrl,
  'httpsAddressNotPlainIp' => l10n.httpsAddressNotPlainIp,
  'leaseOnly' => l10n.leaseOnly,
  'gatewayCleanupConfirmed' => l10n.gatewayCleanupConfirmed,
  'pcpAnnounceAccepted' => l10n.pcpAnnounceAccepted,
  final String text => localizeDiagnosticText(l10n, text),
  _ => value,
};
