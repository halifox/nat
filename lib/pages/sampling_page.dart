import 'package:nat_tester/l10n/diagnostic_evidence_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/diagnostics/stun_sampling.dart';
import 'package:nat_tester/app/server_catalog.dart';
import 'package:nat_tester/widgets/server_picker.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:nat_tester/widgets/workspace_progress.dart';
import 'package:material_3_expressive/material_3_expressive.dart'
    show M3EButton;
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';
import 'package:nat_tester/widgets/diagnostic_layout.dart';

class SamplingPage extends HookWidget {
  const SamplingPage({this.padding = false, super.key});

  final bool padding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final targets = useTextEditingController(
      text: padding
          ? 'stun:stun.hot-chilli.net:3478'
          : '$defaultStunServer\nstun:stun.cloudflare.com:3478',
    );
    final sampleCount = useTextEditingController(text: '5');
    final interval = useTextEditingController(text: padding ? '200' : '1000');
    final sizes = useTextEditingController(
      text: '0, 512, 1024, 1200, 1400, 1600, 2048',
    );
    final family = useState<InternetAddressType>(InternetAddressType.any);
    final runConfiguration = useRef<Map<String, Object?>>({});
    final running = useState(false);
    final stopSignal = useRef<Completer<void>?>(null);
    final failure = useState<String?>(null);
    final data = useState<Map<String, List<BindingSample>>>({});
    final errors = useState<Map<String, String>>({});
    void stop() {
      final signal = stopSignal.value;
      if (signal != null && !signal.isCompleted) signal.complete();
    }

    useEffect(() => stop, const []);

    Future<void> run() async {
      final nodes = targets.text
          .split(RegExp(r'[\s,]+'))
          .where((v) => v.isNotEmpty)
          .toSet()
          .toList();
      final count = int.tryParse(sampleCount.text);
      final delay = int.tryParse(interval.text);
      final steps = padding
          ? sizes.text
                .split(RegExp(r'[\s,]+'))
                .where((v) => v.isNotEmpty)
                .map(int.tryParse)
                .toSet()
                .toList()
          : <int?>[null];
      if (nodes.isEmpty ||
          nodes.length > (padding ? 1 : 8) ||
          count == null ||
          count < 1 ||
          count > 100 ||
          delay == null ||
          delay < 100 ||
          delay > 30000 ||
          steps.isEmpty ||
          steps.length > 16 ||
          (padding &&
              steps.any((size) => size == null || size < 0 || size > 65472))) {
        failure.value = l10n.badSamplingConfiguration;
        return;
      }
      if (padding) steps.sort((first, second) => first!.compareTo(second!));
      final selectedFamily = family.value;
      runConfiguration.value = {
        'addressFamily': selectedFamily.name,
        'servers': nodes.join(', '),
        'samplesPerGroup': count,
        'intervalMs': delay,
      };
      failure.value = null;
      data.value = {};
      errors.value = {};
      final stopRequested = Completer<void>();
      stopSignal.value = stopRequested;
      running.value = true;
      try {
        await runStunSampling(
          nodes: nodes,
          steps: steps,
          count: count,
          delay: delay,
          padding: padding,
          family: selectedFamily,
          stop: stopRequested,
          onSamples: (label, samples) {
            if (context.mounted) data.value = {...data.value, label: samples};
          },
          onError: (node, error) {
            if (context.mounted) {
              errors.value = {...errors.value, node: '$error'};
            }
          },
        );
      } finally {
        if (context.mounted) running.value = false;
      }
    }

    return WorkspacePanes(
      emptySupporting: l10n.runForEvidence,
      primary: [
        WorkspaceHeader(
          padding ? l10n.udpLargePackets : l10n.compareServerStability,
          description: padding
              ? l10n.udpPacketRoundTripHelp
              : l10n.samplingHelp,
        ),
        DiagnosticPanel(
          title: padding ? l10n.packetSizeLadder : l10n.samplingConfiguration,
          children: [
            TextField(
              controller: targets,
              enabled: !running.value,
              maxLines: padding ? 1 : 3,
              decoration: InputDecoration(
                labelText: padding
                    ? l10n.stunServerAddress
                    : l10n.stunServersOnePerLine,
                suffixIcon: ServerPicker(
                  kinds: const {NodeKind.stun, NodeKind.behavior},
                  controller: targets,
                  enabled: !running.value,
                  onSelected: (address) {
                    final lines = targets.text.trim().split('\n');
                    if (padding) {
                      targets.text = address;
                    } else if (!lines.contains(address)) {
                      targets.text = [
                        ...lines.where((line) => line.isNotEmpty),
                        address,
                      ].join('\n');
                    }
                  },
                ),
              ),
            ),
            if (padding)
              TextField(
                controller: sizes,
                enabled: !running.value,
                decoration: InputDecoration(labelText: l10n.paddingBytesCsv),
              ),
            DiagnosticColumns(
              children: [
                TextField(
                  controller: sampleCount,
                  enabled: !running.value,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l10n.samplesPerGroup),
                ),
                TextField(
                  controller: interval,
                  enabled: !running.value,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l10n.sampleInterval),
                ),
              ],
            ),
            DropdownButtonFormField<InternetAddressType>(
              isExpanded: true,
              initialValue: family.value,
              decoration: InputDecoration(labelText: l10n.addressFamily),
              items: [
                DropdownMenuItem(
                  value: InternetAddressType.any,
                  child: Text(l10n.automatic),
                ),
                const DropdownMenuItem(
                  value: InternetAddressType.IPv4,
                  child: Text('IPv4'),
                ),
                const DropdownMenuItem(
                  value: InternetAddressType.IPv6,
                  child: Text('IPv6'),
                ),
              ],
              onChanged: running.value
                  ? null
                  : (value) => family.value = value!,
            ),
            if (failure.value != null) DiagnosticError(failure.value!),
            if (running.value) WorkspaceProgress(label: l10n.working),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                M3EButton.filled(
                  onPressed: running.value ? null : run,
                  child: Text(
                    padding ? l10n.startPacketSizeTest : l10n.startSampling,
                  ),
                ),
                if (running.value)
                  M3EButton.outlined(
                    onPressed: stop,
                    child: Text(l10n.stopSampling),
                  ),
                if (!running.value && data.value.isNotEmpty)
                  M3EButton.outlined(
                    onPressed: () => saveDiagnostic(
                      context,
                      padding ? 'udpSize' : 'sampling',
                      {
                        ...runConfiguration.value,
                        for (final entry in data.value.entries)
                          entry.key: {
                            'summary': _summary(entry.value),
                            'samples': entry.value
                                .map((sample) => sample.toJson())
                                .toList(),
                          },
                      },
                    ),
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: Text(l10n.saveResult),
                  ),
              ],
            ),
            if (padding)
              Text(l10n.udpPayloadSizeHelp)
            else
              Text(l10n.firstAttemptRttHelp),
          ],
        ),
      ],
      supporting: [
        for (final entry in errors.value.entries)
          DiagnosticError('${entry.key} · ${entry.value}'),
        DiagnosticColumns(
          children: [
            for (final entry in data.value.entries)
              _SamplePanel(entry.key, entry.value, padding: padding),
          ],
        ),
      ],
    );
  }
}

String _ms(Duration value) =>
    '${(value.inMicroseconds / 1000).toStringAsFixed(1)} ms';

Map<String, Object?> _summary(List<BindingSample> samples) {
  final rtts = samples.map((sample) => sample.firstAttemptRtt).nonNulls.toList()
    ..sort();
  final success = samples.where((sample) => sample.succeeded).length;
  final timeouts = samples.where((sample) => sample.error == 'timeout').length;
  final mapping = samples.map((sample) => sample.mapping).nonNulls.toList();
  var changes = 0;
  for (var i = 1; i < mapping.length; i++) {
    if (mapping[i] != mapping[i - 1]) changes++;
  }
  Duration? percentile(double percentile) =>
      rtts.isEmpty ? null : rtts[(rtts.length * percentile).ceil() - 1];
  final middle = rtts.isEmpty
      ? null
      : (rtts[(rtts.length - 1) ~/ 2] + rtts[rtts.length ~/ 2]) ~/ 2;
  final p95 = percentile(.95);
  final received =
      samples.map((sample) => sample.receivedBytes).nonNulls.toSet().toList()
        ..sort();
  return {
    'serverEndpoint': samples.last.server,
    'successful':
        '$success / ${samples.length}（${(100 * success / samples.length).toStringAsFixed(1)}%）',
    'timedOut':
        '$timeouts / ${samples.length}（${(100 * timeouts / samples.length).toStringAsFixed(1)}%）',
    'retransmissions': samples.where((sample) => sample.attempts > 1).length,
    'medianRtt': middle == null ? null : _ms(middle),
    'p95Rtt': p95 == null ? null : _ms(p95),
    'latestMappedAddress': mapping.lastOrNull,
    'mappingChanges': changes,
    'udpSentReceived':
        '${samples.first.sentBytes} B / ${received.isEmpty ? '—' : '${received.join(', ')} B'}',
  };
}

class _SamplePanel extends StatelessWidget {
  const _SamplePanel(this.title, this.samples, {required this.padding});
  final String title;
  final List<BindingSample> samples;
  final bool padding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final summary = _summary(samples);
    final stats = padding
        ? {
            for (final key in [
              'successful',
              'timedOut',
              'udpSentReceived',
              'medianRtt',
            ])
              key: summary[key],
          }
        : summary;
    final last = samples.last;
    return DiagnosticPanel(
      title: title,
      children: [
        DiagnosticValues({
          for (final entry in stats.entries)
            switch (entry.key) {
              'serverEndpoint' => l10n.serverEndpoint,
              'successful' => l10n.samplesSucceeded,
              'timedOut' => l10n.samplesTimedOut,
              'retransmissions' => l10n.samplesRetransmitted,
              'medianRtt' => l10n.medianRtt,
              'p95Rtt' => 'RTT P95',
              'latestMappedAddress' => l10n.latestMappedAddress,
              'mappingChanges' => l10n.mappingChanges,
              'udpSentReceived' => l10n.udpSentReceived,
              _ => entry.key,
            }: entry.value,
        }),
        if (!padding && samples.any((sample) => sample.firstAttemptRtt != null))
          SizedBox(
            height: 56,
            width: double.infinity,
            child: CustomPaint(
              painter: _LatencyBars(samples, Theme.of(context).colorScheme),
            ),
          ),
        if (last.error != null)
          DiagnosticError(
            l10n.latestSampleError(_sampleError(l10n, last.error!)),
          ),
        ExpansionTile(
          title: Text(l10n.sampleDetailsCount(samples.length)),
          children: [
            for (final sample in samples.reversed)
              ListTile(
                dense: true,
                title: Text(
                  '${TimeOfDay.fromDateTime(sample.time).format(context)} · '
                  '${sample.mapping ?? (sample.error == null ? l10n.sampleNoReply : _sampleError(l10n, sample.error!))}',
                ),
                subtitle: Text(
                  '${sample.elapsed == null ? '—' : _ms(sample.elapsed!)} · '
                  '${l10n.sampleSendCount(sample.attempts)} · ${sample.sentBytes} / ${sample.receivedBytes ?? '—'} B',
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _LatencyBars extends CustomPainter {
  _LatencyBars(this.samples, this.colors);
  final List<BindingSample> samples;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final maximum = samples.fold(
      1,
      (value, sample) =>
          max(value, sample.firstAttemptRtt?.inMicroseconds ?? 0),
    );
    final width = size.width / samples.length;
    final paint = Paint();
    for (final (i, sample) in samples.indexed) {
      final rtt = sample.firstAttemptRtt?.inMicroseconds;
      final height = max(3.0, size.height * (rtt ?? 0) / maximum);
      paint.color = rtt == null ? colors.outlineVariant : colors.primary;
      canvas.drawRect(
        Rect.fromLTWH(
          i * width,
          size.height - height,
          max(1, width * .72),
          height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LatencyBars oldDelegate) =>
      samples != oldDelegate.samples || colors != oldDelegate.colors;
}

String _sampleError(AppLocalizations l10n, String error) => error == 'timeout'
    ? l10n.sampleTimeout
    : localizeDiagnosticText(l10n, error);
