import 'package:nat_tester/l10n/app_localizations.dart';
import 'package:duo_kit/duo_kit.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/tool_catalog.dart';
import 'package:nat_tester/widgets/workspace_panes.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.navigation,
    required this.destinations,
    required this.title,
    required this.canReturnToBranch,
  });

  final StatefulNavigationShell navigation;
  final List<ToolLink> destinations;
  final String title;
  final bool canReturnToBranch;

  void _switchBranch(int selected) => navigation.goBranch(
    selected,
    initialLocation: selected == navigation.currentIndex,
  );

  String _compactLabel(BuildContext context, ToolLink destination) =>
      switch (destination.path) {
        '/' => AppLocalizations.of(context)!.diagnostics,
        '/reports' => AppLocalizations.of(context)!.reports,
        _ => destination.title,
      };

  Widget _rail(
    BuildContext context, {
    required bool extended,
    bool inStrip = false,
  }) => NavigationRail(
    extended: extended,
    labelType: extended ? null : NavigationRailLabelType.all,
    scrollable: true,
    selectedIndex: navigation.currentIndex,
    minExtendedWidth: 196,
    leading: inStrip ? null : _AppMark(extended: extended),
    onDestinationSelected: _switchBranch,
    destinations: [
      for (final destination in destinations)
        NavigationRailDestination(
          icon: Icon(destination.icon),
          label: Text(
            inStrip || destination.path == overview.path
                ? _compactLabel(context, destination)
                : destination.title,
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildShell(context, constraints.maxWidth),
  );

  Widget _buildShell(BuildContext context, double width) {
    final geometry = FoldGeometry.of(context);
    final hasVerticalBar =
        geometry.verticalBarEdge != FoldVerticalBarEdge.unspecified ||
        (geometry.strip != null && FoldHinge.maybeOf(context) != null);
    final systemNavigation = hasVerticalBar || geometry.division != null;
    final availableWidth = width - geometry.viewPadding.horizontal;
    final wide = !systemNavigation && availableWidth >= 780;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final header = AppBar(
      primary: !wide,
      title: Text(
        canReturnToBranch || navigation.currentIndex != 0
            ? title
            : 'NAT Toolbox',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      leading: canReturnToBranch
          ? BackButton(
              onPressed: () {
                final router = GoRouter.of(context);
                if (router.canPop()) {
                  router.pop();
                } else {
                  navigation.goBranch(
                    navigation.currentIndex,
                    initialLocation: true,
                  );
                }
              },
            )
          : null,
    );
    final platform = Theme.of(context).platform;

    return CallbackShortcuts(
      bindings: wide
          ? {
              for (final (destination, key) in [
                LogicalKeyboardKey.digit1,
                LogicalKeyboardKey.digit2,
                LogicalKeyboardKey.digit3,
                LogicalKeyboardKey.digit4,
                LogicalKeyboardKey.digit5,
              ].indexed)
                SingleActivator(
                  key,
                  control: platform != TargetPlatform.macOS,
                  meta: platform == TargetPlatform.macOS,
                ): () =>
                    navigation.goBranch(destination),
            }
          : const {},
      child: FoldScaffold(
        detectStrip: hasVerticalBar,
        navigationBuilder: (context, placement) {
          if (wide) {
            return SizedBox(height: geometry.viewPadding.bottom);
          }
          if (placement.axis == Axis.vertical) {
            return Material(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: SafeArea(
                child: _rail(context, extended: false, inStrip: true),
              ),
            );
          }
          if (keyboardOpen) return const SizedBox.shrink();
          return NavigationBar(
            selectedIndex: navigation.currentIndex,
            onDestinationSelected: _switchBranch,
            destinations: [
              for (final destination in destinations)
                NavigationDestination(
                  icon: Icon(destination.icon),
                  label: _compactLabel(context, destination),
                ),
            ],
          );
        },
        body: Scaffold(
          appBar: wide ? null : header,
          body: SafeArea(
            top: wide,
            child: Row(
              children: [
                SizedBox(
                  key: const ValueKey('desktop navigation'),
                  width: wide ? null : 0,
                  child: wide
                      ? _rail(context, extended: availableWidth >= 1080)
                      : null,
                ),
                if (wide) const VerticalDivider(width: 1),
                Expanded(
                  key: const ValueKey('workspace'),
                  child: Column(
                    children: [
                      if (wide && canReturnToBranch)
                        SizedBox(
                          height: header.preferredSize.height,
                          child: header,
                        )
                      else
                        const SizedBox.shrink(),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) => WorkspaceViewport(
                            width: constraints.maxWidth,
                            child: FocusTraversalGroup(child: navigation),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark({required this.extended});
  final bool extended;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Icon(
                Icons.swap_horiz_rounded,
                color: theme.colorScheme.onPrimary,
              ),
            ),
          ),
          if (extended)
            Text(
              'NAT Toolbox',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }
}
