import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/reports/report_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/diagnostics/nat_diagnostics.dart';
import 'dart:io';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/editable_combo_action_tile.dart';
import 'package:nat_tester/widgets/expander_section.dart';
import 'package:nat_tester/widgets/number_field_tile.dart';
import 'package:nat_tester/widgets/read_only_value_tile.dart';
import 'package:nat_tester/widgets/select_field_tile.dart';
import 'package:nat_tester/widgets/switch_tile.dart';
import 'package:nat_tester/widgets/text_field_tile.dart';

enum _AddressFamilyOption {
  auto(null, '自动'),
  ipv4(InternetAddressType.IPv4, 'IPv4'),
  ipv6(InternetAddressType.IPv6, 'IPv6');

  const _AddressFamilyOption(this.type, this.label);

  final InternetAddressType? type;
  final String label;

  @override
  String toString() => label;
}

class NatDiagnosticsPage extends HookWidget {
  const NatDiagnosticsPage({super.key, this.initialServer});

  final String? initialServer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final serverUri = useState<String>(
      initialServer ?? 'stun:stun.hot-chilli.net:3478',
    );
    final localIp = useState<String>('');
    final addressFamily = useState<_AddressFamilyOption>(
      _AddressFamilyOption.auto,
    );
    final localPort = useState<int>(0);
    final initialRtoMs = useState<int>(200);
    final maxRetransmissions = useState<int>(2);
    final responseTimeoutMultiplier = useState<int>(2);
    final requestTimeoutMs = useState<int>(1000);
    final initialBindingLifetimeProbeMs = useState<int>(300);
    final maxBindingLifetimeProbeMs = useState<int>(1000);
    final bindingLifetimePrecisionMs = useState<int>(200);
    final fragmentPaddingBytes = useState<int>(1024);
    final includeFingerprint = useState<bool>(true);
    final software = useState<String>('');
    final diagnostics = useMemoized(NatDiagnostics.new);
    useListenable(diagnostics);
    useEffect(() => diagnostics.dispose, [diagnostics]);
    final warnings = diagnostics.report?.warnings ?? const <String>[];

    List<Widget> advancedSettings() => <Widget>[
      TextFieldTile(
        icon: Icons.tune,
        title: l10n.localBindAddress,
        description: l10n.localBindAddressHelp,
        placeholder: '',
        value: localIp.value,
        onChanged: (String value) {
          localIp.value = value;
        },
      ),
      SelectFieldTile<_AddressFamilyOption>(
        icon: Icons.tune,
        title: l10n.addressFamily,
        description: l10n.addressFamilyHelp,
        options: _AddressFamilyOption.values,
        value: addressFamily.value,
        onChanged: (_AddressFamilyOption value) {
          addressFamily.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.tune,
        title: l10n.localBindPort,
        description: l10n.localBindPortHelp,
        placeholder: 0,
        value: localPort.value,
        onChanged: (int value) {
          localPort.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.schedule,
        title: l10n.initialRetryTimeout,
        description: l10n.initialRetryTimeoutHelp,
        placeholder: 200,
        value: initialRtoMs.value,
        onChanged: (int value) {
          initialRtoMs.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.sync,
        title: l10n.maxRetransmits,
        description: l10n.maxRetransmitsHelp,
        placeholder: 2,
        value: maxRetransmissions.value,
        onChanged: (int value) {
          maxRetransmissions.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.tune,
        title: l10n.requestTimeout,
        description: l10n.requestTimeoutHelp,
        placeholder: 1000,
        value: requestTimeoutMs.value,
        onChanged: (int value) {
          requestTimeoutMs.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.tune,
        title: l10n.responseTimeoutMultiplier,
        description: l10n.responseTimeoutMultiplierHelp,
        placeholder: 2,
        value: responseTimeoutMultiplier.value,
        onChanged: (int value) {
          responseTimeoutMultiplier.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.tune,
        title: l10n.initialLifetimeProbe,
        description: l10n.initialLifetimeProbeHelp,
        placeholder: 300,
        value: initialBindingLifetimeProbeMs.value,
        onChanged: (int value) {
          initialBindingLifetimeProbeMs.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.tune,
        title: l10n.maxLifetimeProbe,
        description: l10n.maxLifetimeProbeHelp,
        placeholder: 1000,
        value: maxBindingLifetimeProbeMs.value,
        onChanged: (int value) {
          maxBindingLifetimeProbeMs.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.tune,
        title: l10n.lifetimePrecision,
        description: l10n.lifetimePrecisionHelp,
        placeholder: 200,
        value: bindingLifetimePrecisionMs.value,
        onChanged: (int value) {
          bindingLifetimePrecisionMs.value = value;
        },
      ),
      NumberFieldTile(
        icon: Icons.inventory_2_outlined,
        title: l10n.fragmentPaddingBytes,
        description: l10n.fragmentPaddingBytesHelp,
        placeholder: 1024,
        value: fragmentPaddingBytes.value,
        onChanged: (int value) {
          fragmentPaddingBytes.value = value;
        },
      ),
      SwitchTile(
        icon: Icons.fingerprint,
        title: l10n.includeFingerprint,
        description: l10n.includeFingerprintHelp,
        value: includeFingerprint.value,
        onChanged: (bool value) {
          includeFingerprint.value = value;
        },
      ),
      TextFieldTile(
        icon: Icons.tune,
        title: l10n.clientSoftware,
        description: l10n.clientSoftwareHelp,
        placeholder: '',
        value: software.value,
        onChanged: (String value) {
          software.value = value;
        },
      ),
    ];
    final result = diagnostics.report;
    return LayoutBuilder(
      builder: (context, viewport) => WorkspacePanes(
        primary: [
          WorkspaceHeader(
            l10n.natMappingAndFiltering,
            description: l10n.natMappingAndFilteringHelp,
          ),
          EditableComboActionTile(
            icon: Icons.dns_outlined,
            title: l10n.stunServerUri,
            description: l10n.stunServerUriHelp,
            options: const <String>[
              'stun:stun.hot-chilli.net:3478',
              'stun:stun.l.google.com:19302',
              'stun:stun.cloudflare.com:3478',
              'stun:global.stun.twilio.com:3478',
              'stun:stun.nextcloud.com:443',
              'stun:stun.sipgate.net:3478',
              'stun:stun.ekiga.net:3478',
              'stun:stun.ideasip.com:3478',
              'stun:stun.callwithus.com:3478',
              'stun:stun.voipbuster.com:3478',
              'stun:stun.voiparound.com:3478',
              'stun:stun.voipstunt.com:3478',
              'stun:stun.counterpath.com:3478',
              'stun:stun.internetcalls.com:3478',
              'stun:stun.freeswitch.org:3478',
            ],
            value: serverUri.value,
            onChanged: (String value) {
              serverUri.value = value;
            },
            buttonText: diagnostics.running ? l10n.probeRunning : l10n.runProbe,
            onPressed: diagnostics.running
                ? null
                : () => diagnostics.run(
                    (onLog) => NatDetector.fromUri(
                      serverUri.value,
                      localIp: localIp.value.isEmpty ? null : localIp.value,
                      addressType: addressFamily.value.type,
                      localPort: localPort.value,
                      initialRto: Duration(milliseconds: initialRtoMs.value),
                      maxRetransmissions: maxRetransmissions.value,
                      responseTimeoutMultiplier:
                          responseTimeoutMultiplier.value,
                      requestTimeout: Duration(
                        milliseconds: requestTimeoutMs.value,
                      ),
                      initialBindingLifetimeProbe: Duration(
                        milliseconds: initialBindingLifetimeProbeMs.value,
                      ),
                      maxBindingLifetimeProbe: Duration(
                        milliseconds: maxBindingLifetimeProbeMs.value,
                      ),
                      bindingLifetimePrecision: Duration(
                        milliseconds: bindingLifetimePrecisionMs.value,
                      ),
                      fragmentPaddingBytes: fragmentPaddingBytes.value,
                      includeFingerprint: includeFingerprint.value,
                      onLog: onLog,
                      software: software.value.isEmpty ? null : software.value,
                    ),
                  ),
          ),
          if (diagnostics.running) WorkspaceProgress(label: l10n.working),
          if (result != null)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => saveDiagnostic(context, 'nat', {
                  'reachability': result.reachability.name,
                  'natDetected': result.isNatted,
                  'mappingBehavior': result.mappingBehavior.name,
                  'filteringBehavior': result.filteringBehavior.name,
                  'legacyNatType': result.legacyNatType.name,
                  'localEndpoint': result.localAddress,
                  'mappedAddress': result.mappedAddress,
                  'serverEndpoint': result.serverEndpoint,
                  'mappingLifetimeMs':
                      result.bindingLifetimeEstimate?.inMilliseconds,
                  'hairpinning': result.hairpinning.name,
                  'fragmentHandling': result.fragmentHandling.name,
                  'OTHER-ADDRESS': result.serverCapabilities.otherAddress.name,
                  'RESPONSE-ORIGIN':
                      result.serverCapabilities.responseOrigin.name,
                  'CHANGE-REQUEST':
                      result.serverCapabilities.changeRequest.name,
                  'RESPONSE-PORT': result.serverCapabilities.responsePort.name,
                  'PADDING': result.serverCapabilities.padding.name,
                  'warnings': result.warnings,
                }),
                icon: const Icon(Icons.bookmark_add_outlined),
                label: Text(l10n.saveResult),
              ),
            ),
          if (viewport.maxWidth < 680)
            OutlinedButton.icon(
              icon: const Icon(Icons.tune),
              label: Text(l10n.advancedParameters),
              onPressed: diagnostics.running
                  ? null
                  : () => Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/nat/settings'),
                        builder: (context) => Scaffold(
                          appBar: AppBar(
                            title: Text(l10n.natAdvancedParameters),
                          ),
                          body: SafeArea(
                            child: ListenableBuilder(
                              listenable: Listenable.merge([
                                addressFamily,
                                includeFingerprint,
                              ]),
                              builder: (context, _) => DiagnosticLayout(
                                children: [
                                  DiagnosticPanel(
                                    title: l10n.probeConfiguration,
                                    children: advancedSettings(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            )
          else
            ExpanderSection(
              title: l10n.advancedParameters,
              children: advancedSettings(),
            ),
        ],
        supporting: [
          if (result == null &&
              !diagnostics.running &&
              diagnostics.error == null)
            WorkspaceSection(
              l10n.resultsAndEvidence,
              children: [Text(l10n.natResultsHelp)],
            ),
          if (diagnostics.running)
            WorkspaceSection(
              l10n.probing,
              children: [Text(l10n.probeProgressHelp)],
            ),
          ExpanderSection(
            key: ValueKey(result != null),
            title: l10n.probeResults,
            initiallyExpanded: result != null,
            children: <Widget>[
              ReadOnlyValueTile(
                l10n.reachability,
                diagnosticEnumLabel(l10n, diagnostics.report?.reachability),
                icon: Icons.wifi,
                description: l10n.reachabilityHelp,
              ),
              ReadOnlyValueTile(
                l10n.natPresent,
                diagnosticBoolLabel(l10n, diagnostics.report?.isNatted),
                icon: Icons.router,
                description: l10n.natPresentHelp,
              ),
              ReadOnlyValueTile(
                l10n.mappingBehavior,
                diagnosticEnumLabel(l10n, diagnostics.report?.mappingBehavior),
                icon: Icons.tune,
                description: l10n.mappingBehaviorHelp,
              ),
              ReadOnlyValueTile(
                l10n.filteringBehavior,
                diagnosticEnumLabel(
                  l10n,
                  diagnostics.report?.filteringBehavior,
                ),
                icon: Icons.filter_alt_outlined,
                description: l10n.filteringBehaviorHelp,
              ),
              ReadOnlyValueTile(
                l10n.legacyNatType,
                diagnosticEnumLabel(l10n, diagnostics.report?.legacyNatType),
                icon: Icons.label_outline,
                description: l10n.legacyNatTypeHelp,
              ),
              ReadOnlyValueTile(
                l10n.localAddress,
                ValueFormatters.formatValue(diagnostics.report?.localAddress),
                icon: Icons.location_on_outlined,
                description: l10n.localAddressHelp,
              ),
              ReadOnlyValueTile(
                l10n.publicMappedAddress,
                ValueFormatters.formatValue(diagnostics.report?.mappedAddress),
                icon: Icons.public,
                description: l10n.publicMappedAddressHelp,
              ),
              ReadOnlyValueTile(
                l10n.stunServerEndpoint,
                ValueFormatters.formatValue(diagnostics.report?.serverEndpoint),
                icon: Icons.tune,
                description: l10n.stunServerEndpointHelp,
              ),
            ],
          ),
          ExpanderSection(
            title: l10n.extendedCapabilities,
            children: <Widget>[
              ReadOnlyValueTile(
                l10n.estimatedMappingLifetime,
                diagnosticDurationLabel(
                  l10n,
                  diagnostics.report?.bindingLifetimeEstimate,
                ),
                icon: Icons.history,
                description: l10n.estimatedMappingLifetimeHelp,
              ),
              ReadOnlyValueTile(
                l10n.hairpinSupport,
                diagnosticEnumLabel(l10n, diagnostics.report?.hairpinning),
                icon: Icons.tune,
                description: l10n.hairpinSupportHelp,
              ),
              ReadOnlyValueTile(
                l10n.fragmentHandling,
                diagnosticEnumLabel(l10n, diagnostics.report?.fragmentHandling),
                icon: Icons.inventory_2_outlined,
                description: l10n.fragmentHandlingHelp,
              ),
              ReadOnlyValueTile(
                l10n.algDetection,
                diagnosticBoolLabel(l10n, diagnostics.report?.algDetected),
                icon: Icons.shield_outlined,
                description: l10n.algDetectionHelp,
              ),
            ],
          ),
          ExpanderSection(
            title: l10n.serverCapabilities,
            children: <Widget>[
              ReadOnlyValueTile(
                l10n.otherAddressSupport,
                diagnosticEnumLabel(
                  l10n,
                  diagnostics.report?.serverCapabilities.otherAddress,
                ),
                icon: Icons.tune,
                description: l10n.otherAddressHelp,
              ),
              ReadOnlyValueTile(
                l10n.responseOriginSupport,
                diagnosticEnumLabel(
                  l10n,
                  diagnostics.report?.serverCapabilities.responseOrigin,
                ),
                icon: Icons.tune,
                description: l10n.responseOriginHelp,
              ),
              ReadOnlyValueTile(
                l10n.changeRequestSupport,
                diagnosticEnumLabel(
                  l10n,
                  diagnostics.report?.serverCapabilities.changeRequest,
                ),
                icon: Icons.tune,
                description: l10n.changeRequestHelp,
              ),
              ReadOnlyValueTile(
                l10n.responsePortSupport,
                diagnosticEnumLabel(
                  l10n,
                  diagnostics.report?.serverCapabilities.responsePort,
                ),
                icon: Icons.cable,
                description: l10n.responsePortHelp,
              ),
              ReadOnlyValueTile(
                l10n.paddingSupport,
                diagnosticEnumLabel(
                  l10n,
                  diagnostics.report?.serverCapabilities.padding,
                ),
                icon: Icons.tune,
                description: l10n.paddingSupportHelp,
              ),
            ],
          ),
          ExpanderSection(
            title: l10n.diagnosticInformation,
            initiallyExpanded: true,
            children: <Widget>[
              ReadOnlyValueTile(
                l10n.errorDetails,
                diagnostics.error == null
                    ? ValueFormatters.unavailable
                    : localizeDiagnosticText(l10n, diagnostics.error!),
                icon: Icons.error_outline,
                description: l10n.errorDetailsHelp,
              ),
              ReadOnlyValueTile(
                l10n.warningDetails,
                warnings.isEmpty
                    ? ValueFormatters.unavailable
                    : warnings
                          .map(
                            (warning) => diagnosticEvidenceLabel(l10n, warning),
                          )
                          .join('\n'),
                icon: Icons.warning_amber,
                description: l10n.warningDetailsHelp,
                maxLines: warnings.isEmpty ? 1 : 8,
              ),
            ],
          ),
          ExpanderSection(
            title: l10n.runLog,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableOutput(
                  diagnostics.logs
                      .map((entry) {
                        final (time, code) = entry;
                        return '${TimeOfDay.fromDateTime(time).format(context)}  ${diagnosticEvidenceLabel(l10n, code)}';
                      })
                      .join('\n'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
