import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nat_tester/app/tool_catalog.dart';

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

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 780;
      final index = navigation.currentIndex;

      final header = AppBar(
        primary: !wide,
        title: Text(
          canReturnToBranch || index != 0 ? title : 'NAT Toolbox',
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
                    navigation.goBranch(index, initialLocation: true);
                  }
                },
              )
            : null,
      );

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
                    control: Theme.of(context).platform != TargetPlatform.macOS,
                    meta: Theme.of(context).platform == TargetPlatform.macOS,
                  ): () =>
                      navigation.goBranch(destination),
              }
            : const {},
        child: Scaffold(
          appBar: wide ? null : header,
          bottomNavigationBar:
              wide || MediaQuery.viewInsetsOf(context).bottom > 0
              ? null
              : NavigationBar(
                  selectedIndex: index,
                  onDestinationSelected: (selected) => navigation.goBranch(
                    selected,
                    initialLocation: selected == index,
                  ),
                  destinations: [
                    for (final destination in destinations)
                      NavigationDestination(
                        icon: Icon(destination.icon),
                        label: switch (destination.path) {
                          '/' => '诊断',
                          '/reports' => '报告',
                          _ => destination.title,
                        },
                      ),
                  ],
                ),
          body: SafeArea(
            top: wide,
            child: Row(
              children: [
                if (wide) ...[
                  NavigationRail(
                    extended: constraints.maxWidth >= 1080,
                    labelType: constraints.maxWidth >= 1080
                        ? null
                        : NavigationRailLabelType.all,
                    scrollable: true,
                    selectedIndex: index,
                    minExtendedWidth: 196,
                    leading: _AppMark(extended: constraints.maxWidth >= 1080),
                    onDestinationSelected: (selected) => navigation.goBranch(
                      selected,
                      initialLocation: selected == index,
                    ),
                    destinations: [
                      for (final destination in destinations)
                        NavigationRailDestination(
                          icon: Icon(destination.icon),
                          label: Text(
                            destination == overview ? '诊断' : destination.title,
                          ),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  child: Column(
                    children: [
                      if (wide && canReturnToBranch)
                        SizedBox(
                          height: header.preferredSize.height,
                          child: header,
                        )
                      else
                        const SizedBox.shrink(),
                      Expanded(child: FocusTraversalGroup(child: navigation)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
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
