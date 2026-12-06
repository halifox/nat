import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/widgets/workspace_header.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

class SessionHub extends StatelessWidget {
  const SessionHub({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final colors = Theme.of(context).colorScheme;
    return WorkspacePanes(
      primary: [
        WorkspaceHeader(l10n.twoPeerTests, description: l10n.peerHubHelp),
        Material(
          color: colors.primaryContainer,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
            bottomLeft: Radius.circular(24),
            bottomRight: Radius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: WorkspaceSection(
              l10n.connectByInvitation,
              children: [
                Text(
                  l10n.peerInvitationHelp,
                  style: TextStyle(color: colors.onPrimaryContainer),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => context.push('/sessions/new'),
                      icon: const Icon(Icons.add_link),
                      label: Text(l10n.createPeerTest),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/sessions/join'),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: Text(l10n.joinPeerTest),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
      supporting: [
        WorkspaceSection(
          l10n.chooseVerificationMethod,
          children: [
            for (final (link, label, detail) in [
              (direct, l10n.manualUdpDirect, l10n.manualUdpDetail),
              (inbound, l10n.inboundTest, l10n.inboundTestDetail),
              (echo, l10n.controlledEcho, l10n.controlledEchoDetail),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(link.icon),
                title: Text(label),
                subtitle: Text(detail),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(link.path),
              ),
          ],
        ),
      ],
    );
  }
}
