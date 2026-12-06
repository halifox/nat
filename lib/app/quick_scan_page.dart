import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/reports/report_labels.dart';
import 'dart:async';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton, M3EButtonSize, M3ETheme, M3EThemeData;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/preferences.dart';
import 'package:nat_tester/app/quick_scan.dart';
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:nat_tester/reports/copy_report_summary.dart';
import 'package:nat_tester/reports/diagnostic_findings.dart';
import 'package:nat_tester/reports/report_findings.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class QuickScanPage extends StatefulWidget {
  const QuickScanPage({super.key, this.preset, this.home = false});

  final String? preset;
  final bool home;

  @override
  State<QuickScanPage> createState() => _QuickScanPageState();
}

class _QuickScanPageState extends State<QuickScanPage> {
  AppLocalizations get l10n => _localizations(context);
  final _server = TextEditingController(text: defaultBindingNode);
  final _behavior = TextEditingController(text: defaultBehaviorNode);
  final _label = TextEditingController();
  final _scan = QuickScan.instance;
  final _history = DiagnosticHistory.instance;
  late final _historyLoad = _history.load();
  QuickFamily _family = QuickFamily.both;

  @override
  void initState() {
    super.initState();
    final name = widget.preset;
    if (name == null) return;
    final preset = AppPreferences.instance.presets
        .where((item) => item.name == name)
        .firstOrNull;
    if (preset != null) {
      _server.text = preset.server;
      _behavior.text = preset.behaviorServer ?? defaultBehaviorNode;
      _family = preset.family;
    }
  }

  Future<void> _savePreset() async {
    final source = _server.text.trim();
    final name = _label.text.trim();
    try {
      if (name.isEmpty ||
          source.isEmpty ||
          source.contains('@') ||
          _behavior.text.contains('@')) {
        throw FormatException(l10n.presetRequirements);
      }
      await AppPreferences.instance.savePreset(
        QuickPreset(
          name,
          source,
          _family,
          behaviorServer: _behavior.text.trim(),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.presetSaved)));
      }
    } catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.settingsSaveError('$failure'))),
        );
      }
    }
  }

  @override
  void dispose() {
    _server.dispose();
    _behavior.dispose();
    _label.dispose();
    super.dispose();
  }

  void _start() {
    unawaited(
      _scan.start(
        server: _server.text.trim(),
        behaviorServer: _behavior.text.trim(),
        label: _label.text.trim(),
        familyChoice: _family,
      ),
    );
    if (_scan.record case final record?) {
      context.push('/diagnostics/run/${record.id}');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _scan,
    builder: (context, _) {
      final compact = WorkspaceViewport.usesBottomActions(context);
      final pinActions =
          compact && MediaQuery.viewInsetsOf(context).bottom == 0;
      final action = _StartAction(
        size: compact ? M3EButtonSize.sm : M3EButtonSize.md,
        running: _scan.active,
        onPressed: _scan.active && _scan.record != null
            ? () => context.push('/diagnostics/run/${_scan.record!.id}')
            : _start,
      );
      return Column(
        children: [
          Expanded(
            child: WorkspacePanes(
              primary: [
                _ScanHero(action: pinActions ? null : action),
                ExpansionTile(
                  title: Text(l10n.serversFamiliesPresets),
                  leading: const Icon(Icons.tune_rounded),
                  childrenPadding: const EdgeInsets.all(12),
                  initiallyExpanded: !widget.home,
                  children: [
                    if (AppPreferences.instance.presets.isNotEmpty)
                      PopupMenuButton<QuickPreset>(
                        tooltip: l10n.choosePreset,
                        enabled: !_scan.active,
                        onSelected: (preset) => setState(() {
                          _server.text = preset.server;
                          _behavior.text =
                              preset.behaviorServer ?? defaultBehaviorNode;
                          _family = preset.family;
                        }),
                        itemBuilder: (_) => [
                          for (final preset in AppPreferences.instance.presets)
                            PopupMenuItem(
                              value: preset,
                              child: Text(preset.name),
                            ),
                        ],
                        child: ListTile(
                          title: Text(l10n.choosePreset),
                          trailing: const Icon(Icons.expand_more),
                        ),
                      ),
                    TextField(
                      controller: _server,
                      enabled: !_scan.active,
                      decoration: InputDecoration(
                        labelText: l10n.basicStunServer,
                        suffixIcon: ServerPicker(
                          kinds: {NodeKind.stun, NodeKind.behavior},
                          controller: _server,
                          enabled: !_scan.active,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _behavior,
                      enabled: !_scan.active,
                      decoration: InputDecoration(
                        labelText: l10n.natBehaviorServer,
                        suffixIcon: ServerPicker(
                          kinds: {NodeKind.behavior},
                          controller: _behavior,
                          enabled: !_scan.active,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _label,
                      enabled: !_scan.active,
                      decoration: InputDecoration(
                        labelText: l10n.optionalNetworkNote,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<QuickFamily>(
                      isExpanded: true,
                      key: ValueKey(_family),
                      initialValue: _family,
                      decoration: InputDecoration(
                        labelText: l10n.addressFamily,
                      ),
                      items: [
                        for (final family in QuickFamily.values)
                          DropdownMenuItem(
                            value: family,
                            child: Text(switch (family) {
                              QuickFamily.both => l10n.bothAddressFamilies,
                              QuickFamily.ipv4 => l10n.ipv4Only,
                              QuickFamily.ipv6 => l10n.ipv6Only,
                            }),
                          ),
                      ],
                      onChanged: _scan.active
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _family = value);
                              }
                            },
                    ),
                    TextButton(
                      onPressed: _scan.active ? null : _savePreset,
                      child: Text(l10n.savePreset),
                    ),
                  ],
                ),
              ],
              supporting: [
                if (widget.home) ...[
                  FutureBuilder<void>(
                    future: _historyLoad,
                    builder: (context, snapshot) => ListenableBuilder(
                      listenable: _history,
                      builder: (context, _) {
                        final recent = _history.records.firstOrNull;
                        return WorkspaceSection(
                          l10n.recentReports,
                          children: [
                            if (snapshot.hasError)
                              Text(l10n.historyUnavailable)
                            else if (recent == null)
                              Text(l10n.firstReportHelp)
                            else
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.description_outlined),
                                title: Text(reportTitle(l10n, recent.title)),
                                subtitle: Text(
                                  reportNetwork(l10n, recent.network),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () =>
                                    context.push('/reports/${recent.id}'),
                              ),
                            if (recent != null)
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: TextButton(
                                  onPressed: () => context.go('/reports'),
                                  child: Text(l10n.viewAllReports),
                                ),
                              ),
                            const Divider(),
                          ],
                        );
                      },
                    ),
                  ),
                  WorkspaceSection(
                    l10n.focusedTroubleshooting,
                    children: [
                      for (final (label, description, path, icon) in [
                        (
                          l10n.natDiagnostics,
                          l10n.checkMappingAndFiltering,
                          '/tools/nat',
                          Icons.router_outlined,
                        ),
                        (
                          l10n.networkInterfaces,
                          l10n.inspectLocalAddresses,
                          '/network',
                          Icons.lan_outlined,
                        ),
                        (
                          l10n.twoPeerTests,
                          l10n.verifyPeerPaths,
                          '/sessions',
                          Icons.device_hub,
                        ),
                      ])
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(icon),
                          title: Text(label),
                          subtitle: Text(description),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push(path),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (pinActions) WorkspaceActions(children: [action]),
        ],
      );
    },
  );
}

class _StartAction extends StatelessWidget {
  const _StartAction({
    required this.size,
    required this.running,
    required this.onPressed,
  });

  final M3EButtonSize size;
  final bool running;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => M3EButton.filled(
    size: size,
    icon: Icon(running ? Icons.timeline : Icons.play_arrow_rounded),
    label: Text(
      running
          ? _localizations(context).viewRunningScan
          : _localizations(context).startTest,
    ),
    onPressed: onPressed,
  );
}

class _ScanHero extends StatelessWidget {
  const _ScanHero({this.action});

  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final l10n = _localizations(context);
    final theme = Theme.of(context);
    final palette = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final foreground = dark ? palette.onPrimaryContainer : palette.onPrimary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? palette.primaryContainer : palette.primary,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(8),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(action == null ? 24 : 32),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 18,
            children: [
              ExcludeSemantics(
                child: Row(
                  spacing: 6,
                  children: [
                    for (final (width, height) in const [
                      (10.0, 16.0),
                      (10.0, 29.0),
                      (10.0, 22.0),
                      (32.0, 7.0),
                      (8.0, 7.0),
                      (46.0, 7.0),
                    ])
                      Container(
                        width: width,
                        height: height,
                        decoration: BoxDecoration(
                          color: foreground.withValues(
                            alpha: width > 35 ? .45 : .85,
                          ),
                          borderRadius: BorderRadius.circular(50),
                        ),
                      ),
                  ],
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  l10n.checkCurrentNetwork,
                  style:
                      (action == null
                              ? theme.textTheme.headlineLarge
                              : theme.textTheme.displayMedium)
                          ?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w800,
                          ),
                ),
              ),
              Text(
                l10n.scanHeroDetail,
                style: theme.textTheme.bodyLarge?.copyWith(color: foreground),
              ),
              if (action case final button?)
                M3ETheme(
                  data: M3EThemeData.fromMaterial(
                    theme.copyWith(
                      colorScheme: palette.copyWith(
                        primary: foreground,
                        onPrimary: dark
                            ? palette.primaryContainer
                            : palette.primary,
                      ),
                    ),
                  ),
                  child: button,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class DiagnosticRunPage extends StatelessWidget {
  const DiagnosticRunPage({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final l10n = _localizations(context);
    final scan = QuickScan.instance;
    return ListenableBuilder(
      listenable: scan,
      builder: (context, _) {
        final record = scan.record;
        if (record == null || record.id != id) {
          return DiagnosticLayout(
            children: [
              WorkspaceHeader(l10n.findScanReport),
              Text(l10n.scanNotInSession),
              TextButton(
                onPressed: () => context.go('/reports/$id'),
                child: Text(l10n.findReportInHistory),
              ),
            ],
          );
        }
        final compact = WorkspaceViewport.usesBottomActions(context);
        final status = scan.active
            ? (scan.cancelled ? l10n.stoppingScan : l10n.scanning)
            : runHeadline(record, l10n);
        final mainAction = scan.active
            ? M3EButton.outlined(
                onPressed: scan.cancelled ? null : scan.cancel,
                icon: const Icon(Icons.stop_rounded),
                label: Text(
                  scan.cancelled ? l10n.waitingForStepToFinish : l10n.stopScan,
                ),
              )
            : M3EButton.filled(
                onPressed: () => copyReportSummary(context, record),
                icon: const Icon(Icons.copy),
                label: Text(l10n.copyRedactedSummary),
              );
        final next = scan.active ? null : diagnosticNextStep(record);
        return Column(
          children: [
            Expanded(
              child: WorkspacePanes(
                primary: [
                  Semantics(
                    liveRegion: true,
                    child: WorkspaceHeader(
                      status,
                      description: scan.active ? null : record.network,
                    ),
                  ),
                  if (scan.active) ...[
                    WorkspaceProgress(label: l10n.scanInProgress),
                    _RunSteps(scan),
                  ] else
                    ReportFindings(record),
                  if (scan.error case final message?) DiagnosticError(message),
                  if (!compact || scan.saved)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!compact) mainAction,
                        if (scan.saved)
                          M3EButton.outlined(
                            onPressed: () => context.go('/reports/$id'),
                            child: Text(l10n.viewFullReport),
                          ),
                      ],
                    ),
                ],
                supporting: [
                  if (next != null)
                    WorkspaceSection(
                      l10n.continueTroubleshooting,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.troubleshoot_rounded),
                          title: Text(switch (next) {
                            '/tools/stun/capabilities' =>
                              l10n.checkServerCapabilities,
                            '/tools/sampling' => l10n.compareOtherServers,
                            '/tools/nat' => l10n.retestMappingAndFiltering,
                            _ => l10n.measureMappingLifetime,
                          }),
                          subtitle: Text(switch (next) {
                            '/tools/stun/capabilities' =>
                              l10n.checkBehaviorDiscoverySupport,
                            '/tools/sampling' =>
                              l10n.compareServersForConnectivity,
                            '/tools/nat' => l10n.collectBehaviorEvidence,
                            _ => l10n.confirmMappingLifetime,
                          }),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push(next),
                        ),
                        const Divider(),
                      ],
                    ),
                  WorkspaceSection(
                    l10n.technicalEvidence,
                    children: [
                      if (scan.steps.isEmpty)
                        Text(l10n.waitingForFirstObservation),
                      if (scan.steps.isNotEmpty)
                        ExpansionTile(
                          title: Text(l10n.executionLog),
                          children: [
                            SelectableOutput(
                              scan.steps
                                  .map(
                                    (entry) =>
                                        diagnosticEvidenceLabel(l10n, entry),
                                  )
                                  .join('\n'),
                            ),
                          ],
                        ),
                      if (!scan.active && scan.values.isNotEmpty)
                        ExpansionTile(
                          title: Text(l10n.rawObservations),
                          children: [
                            SelectableOutput(
                              scan.values.entries
                                  .map((e) => '${e.key}  ${e.value}')
                                  .join('\n'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (compact) WorkspaceActions(children: [mainAction]),
          ],
        );
      },
    );
  }
}

class _RunSteps extends StatelessWidget {
  const _RunSteps(this.scan);

  final QuickScan scan;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, step) in scan.plannedSteps.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(switch (index.compareTo(scan.stepIndex)) {
            -1 => Icons.check_circle_outline,
            0 => Icons.radio_button_checked,
            _ => Icons.radio_button_unchecked,
          }),
          title: Semantics(
            liveRegion: index == scan.stepIndex,
            child: Text(
              '${step.family} · ${step.behavior ? _localizations(context).verifyNatBehavior : _localizations(context).queryBasicMapping}',
            ),
          ),
          subtitle: Text(switch (index.compareTo(scan.stepIndex)) {
            -1 => _localizations(context).stepProcessed,
            0 => _localizations(context).stepRunning,
            _ when scan.cancelled => _localizations(context).stepCancelled,
            _ => _localizations(context).stepWaiting,
          }),
        ),
    ],
  );
}

AppLocalizations _localizations(BuildContext context) =>
    AppLocalizations.of(context)!;
