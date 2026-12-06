import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:nat_tester/reports/report_labels.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/reports/diagnostic_history.dart';
import 'package:nat_tester/stun.dart';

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
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reply = hasUdpReply(values, family);
    final timedOut = values['$family.bindingStatus'] == 'timeout';
    final classification = values['$family.classificationStatus'];
    final udp = reply
        ? l10n.udpReplyReceived
        : timedOut
        ? l10n.queryTimedOut
        : values.containsKey('$family.reachability')
        ? l10n.udpUnconfirmed
        : l10n.statusNotRun;
    final mapping = _known(l10n, 'mappingBehavior', NatMappingBehavior.values);
    final filtering = _known(
      l10n,
      'filteringBehavior',
      NatFilteringBehavior.values,
    );
    final openQuestions = [
      if (!reply) l10n.udpReachability,
      if (mapping == null) l10n.mappingBehavior,
      if (filtering == null) l10n.filteringBehavior,
    ];
    final reason = switch (classification) {
      nodeUnsupported => l10n.noRequiredCapability,
      'notRun' => l10n.behaviorTestNotRun,
      'insufficientEvidence' => l10n.insufficientObservations,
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
        _FindingRow(
          l10n.publicMappedAddress,
          hasPublicMapping(values, family) ? l10n.observed : l10n.notObserved,
        ),
        _FindingRow(l10n.natMapping, mapping ?? l10n.statusUndetermined),
        _FindingRow(l10n.natFiltering, filtering ?? l10n.statusUndetermined),
        if (openQuestions.isNotEmpty)
          _FindingRow(
            l10n.pendingConfirmation,
            [openQuestions.join('、'), ?reason].join(' · '),
          ),
      ],
    );
  }

  String? _known(AppLocalizations l10n, String key, List<Enum> candidates) {
    final value = values['$family $key'];
    for (final candidate in candidates) {
      if (candidate.name == 'undetermined' || candidate.name == 'unsupported') {
        continue;
      }
      final label = reportStatus(l10n, candidate.name);
      if (candidate.name == value) return label;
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
