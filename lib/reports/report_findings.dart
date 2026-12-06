import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';
import 'package:nat_tester/value_formatters.dart';

import 'package:nat_tester/reports/diagnostic_findings.dart';

class ReportFindings extends StatelessWidget {
  const ReportFindings(this.record, {super.key});

  final DiagnosticRecord record;

  @override
  Widget build(BuildContext context) {
    final values = record.values;
    final families = diagnosticFamilies(values);
    if (families.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        for (final family in families)
          _FamilyFindings(family: family, values: values),
      ],
    );
  }
}

class _FamilyFindings extends StatelessWidget {
  const _FamilyFindings({required this.family, required this.values});

  final String family;
  final Map<String, Object?> values;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reply = hasUdpReply(values, family);
    final timedOut = values['$family 基础查询状态'] == '超时';
    final classification = values['$family 分类状态'];
    final udp = reply
        ? '已收到 UDP 回复'
        : timedOut
        ? '查询超时'
        : values.containsKey('$family 可达性')
        ? '未确认 UDP 可达'
        : '未执行';
    final mapping = _known('映射行为', NatMappingBehavior.values);
    final filtering = _known('过滤行为', NatFilteringBehavior.values);
    final openQuestions = [
      if (!reply) 'UDP 可达性',
      if (mapping == null) 'NAT 映射行为',
      if (filtering == null) 'NAT 过滤行为',
    ];
    final reason = switch (classification) {
      nodeUnsupported => '当前节点未提供所需能力',
      '未执行' => '行为检测未运行',
      '无充分证据' => '现有观测不足',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: reply ? colors.primaryContainer : colors.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              spacing: 12,
              children: [
                Icon(
                  reply ? Icons.check_circle_outline : Icons.help_outline,
                  color: reply ? colors.onPrimaryContainer : colors.onSurface,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(family, style: theme.textTheme.labelLarge),
                      Text(
                        udp,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        _FindingRow('公网映射', hasPublicMapping(values, family) ? '已观察到' : '未观察到'),
        _FindingRow('NAT 映射', mapping ?? '未判定'),
        _FindingRow('NAT 过滤', filtering ?? '未判定'),
        if (openQuestions.isNotEmpty)
          _FindingRow('待确认', [openQuestions.join('、'), ?reason].join(' · ')),
      ],
    );
  }

  String? _known(String key, List<Enum> candidates) {
    final value = values['$family $key'];
    for (final candidate in candidates) {
      if (candidate.name == 'undetermined' || candidate.name == 'unsupported') {
        continue;
      }
      final label = ValueFormatters.formatEnum(candidate);
      if (label == value) return label;
    }
    return null;
  }
}

class _FindingRow extends StatelessWidget {
  const _FindingRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$label  ',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: value),
            ],
          ),
        ),
      ),
      const Divider(height: 1),
    ],
  );
}
