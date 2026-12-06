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
        failure.value = '请输入有效的服务地址、次数、间隔和报文大小。每次最多 8 个节点或 16 档大小。';
        return;
      }
      if (padding) steps.sort((first, second) => first!.compareTo(second!));
      final selectedFamily = family.value;
      runConfiguration.value = {
        '地址族': selectedFamily.name,
        'STUN 服务': nodes.join(', '),
        '每组采样次数': count,
        '间隔 ms': delay,
      };
      failure.value = null;
      data.value = {};
      errors.value = {};
      final stopRequested = Completer<void>();
      stopSignal.value = stopRequested;
      running.value = true;
      try {
        await Future.wait(
          nodes.map((node) async {
            StunSamplingSession? session;
            try {
              session = await StunSamplingSession.open(
                node,
                type: selectedFamily,
              );
              for (final step in steps) {
                final label = step == null ? node : '$step 字节 PADDING';
                final samples = <BindingSample>[];
                for (var i = 0; i < count && !stopRequested.isCompleted; i++) {
                  final sample = await session.probe(
                    padding: step,
                    attempts: padding ? 1 : 2,
                  );
                  if (!context.mounted) return;
                  samples.add(sample);
                  data.value = {
                    ...data.value,
                    label: List.unmodifiable(samples),
                  };
                  if (!stopRequested.isCompleted &&
                      (i < count - 1 || step != steps.last)) {
                    final tick = Completer<void>();
                    final timer = Timer(
                      Duration(milliseconds: delay),
                      tick.complete,
                    );
                    try {
                      await Future.any([tick.future, stopRequested.future]);
                    } finally {
                      timer.cancel();
                    }
                  }
                }
              }
            } catch (error) {
              if (context.mounted) {
                errors.value = {...errors.value, node: error.toString()};
              }
            } finally {
              await session?.close();
            }
          }),
        );
      } finally {
        if (context.mounted) running.value = false;
      }
    }

    return WorkspacePanes(
      emptySupporting: '运行后在此查看结果与证据。',
      primary: [
        WorkspaceHeader(
          padding ? 'UDP 大包测试' : '比较节点与稳定性',
          description: padding
              ? '观察不同长度的 UDP 报文能否往返。'
              : '对多个节点采样，比较 RTT、超时和映射变化。',
        ),
        DiagnosticPanel(
          title: padding ? '报文大小阶梯' : '采样配置',
          children: [
            TextField(
              controller: targets,
              enabled: !running.value,
              maxLines: padding ? 1 : 3,
              decoration: InputDecoration(
                labelText: padding ? 'STUN 服务地址' : 'STUN 服务地址，每行一个',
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
                decoration: const InputDecoration(
                  labelText: 'PADDING 字节数，逗号分隔',
                ),
              ),
            DiagnosticColumns(
              children: [
                TextField(
                  controller: sampleCount,
                  enabled: !running.value,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '每组采样次数（1–100）'),
                ),
                TextField(
                  controller: interval,
                  enabled: !running.value,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '采样间隔（100–30000 ms）',
                  ),
                ),
              ],
            ),
            DropdownButtonFormField<InternetAddressType>(
              isExpanded: true,
              initialValue: family.value,
              decoration: const InputDecoration(labelText: '地址族'),
              items: const [
                DropdownMenuItem(
                  value: InternetAddressType.any,
                  child: Text('自动'),
                ),
                DropdownMenuItem(
                  value: InternetAddressType.IPv4,
                  child: Text('IPv4'),
                ),
                DropdownMenuItem(
                  value: InternetAddressType.IPv6,
                  child: Text('IPv6'),
                ),
              ],
              onChanged: running.value
                  ? null
                  : (value) => family.value = value!,
            ),
            if (failure.value != null) DiagnosticError(failure.value!),
            if (running.value) const WorkspaceProgress(label: '正在处理'),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                M3EButton.filled(
                  onPressed: running.value ? null : run,
                  child: Text(padding ? '开始阶梯测试' : '开始采样'),
                ),
                if (running.value)
                  M3EButton.outlined(
                    onPressed: stop,
                    child: const Text('停止采样'),
                  ),
                if (!running.value && data.value.isNotEmpty)
                  M3EButton.outlined(
                    onPressed: () => saveDiagnostic(
                      context,
                      padding ? 'UDP 大包测试' : '节点与稳定性',
                      {
                        ...runConfiguration.value,
                        for (final entry in data.value.entries)
                          entry.key: {
                            '汇总': _summary(entry.value),
                            '采样': entry.value
                                .map((sample) => sample.toJson())
                                .toList(),
                          },
                      },
                    ),
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('保存结果'),
                  ),
              ],
            ),
            if (padding)
              const Text('发送与接收大小均为 UDP 负载。分片是否发生取决于路径 MTU。')
            else
              const Text('RTT 统计使用首次请求成功的样本。重传和最终超时单独统计。'),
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
  final timeouts = samples.where((sample) => sample.error == '超时').length;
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
    '服务端点': samples.last.server,
    '成功':
        '$success / ${samples.length}（${(100 * success / samples.length).toStringAsFixed(1)}%）',
    '最终超时':
        '$timeouts / ${samples.length}（${(100 * timeouts / samples.length).toStringAsFixed(1)}%）',
    '发生重传': samples.where((sample) => sample.attempts > 1).length,
    'RTT 中位数': middle == null ? null : _ms(middle),
    'RTT P95': p95 == null ? null : _ms(p95),
    '最近公网映射': mapping.lastOrNull,
    '映射变化次数': changes,
    'UDP 发送 / 接收':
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
    final summary = _summary(samples);
    final stats = padding
        ? {
            for (final key in ['成功', '最终超时', 'UDP 发送 / 接收', 'RTT 中位数'])
              key: summary[key],
          }
        : summary;
    final last = samples.last;
    return DiagnosticPanel(
      title: title,
      children: [
        DiagnosticValues(stats),
        if (!padding && samples.any((sample) => sample.firstAttemptRtt != null))
          SizedBox(
            height: 56,
            width: double.infinity,
            child: CustomPaint(
              painter: _LatencyBars(samples, Theme.of(context).colorScheme),
            ),
          ),
        if (last.error != null) DiagnosticError('最近一次：${last.error}'),
        ExpansionTile(
          title: Text('采样详情（${samples.length}）'),
          children: [
            for (final sample in samples.reversed)
              ListTile(
                dense: true,
                title: Text(
                  '${TimeOfDay.fromDateTime(sample.time).format(context)} · '
                  '${sample.mapping ?? sample.error ?? '未响应'}',
                ),
                subtitle: Text(
                  '${sample.elapsed == null ? '—' : _ms(sample.elapsed!)} · '
                  '${sample.attempts} 次发送 · ${sample.sentBytes} / ${sample.receivedBytes ?? '—'} B',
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
