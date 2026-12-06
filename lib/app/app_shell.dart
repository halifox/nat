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
        title: Text(title),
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
        actions: [
          if (!wide)
            IconButton(
              tooltip: '设置',
              onPressed: () => context.go(settings.path),
              icon: Icon(settings.icon),
            ),
        ],
      );

      return Scaffold(
        appBar: wide ? null : header,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: index < 4 ? index : 1,
                onDestinationSelected: (selected) => navigation.goBranch(
                  selected,
                  initialLocation: selected == index,
                ),
                destinations: [
                  for (final destination in destinations.take(4))
                    NavigationDestination(
                      icon: Icon(destination.icon),
                      label: destination == reports ? '历史' : destination.title,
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
                  selectedIndex: index < 4 ? index : null,
                  trailing: Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: IconButton(
                      tooltip: '设置',
                      isSelected: index == 4,
                      onPressed: () => navigation.goBranch(4),
                      icon: Icon(settings.icon),
                    ),
                  ),
                  onDestinationSelected: (selected) => navigation.goBranch(
                    selected,
                    initialLocation: selected == index,
                  ),
                  destinations: [
                    for (final destination in destinations.take(4))
                      NavigationRailDestination(
                        icon: Icon(destination.icon),
                        label: Text(destination.title),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: Column(
                  children: [
                    if (wide)
                      SizedBox(
                        height: header.preferredSize.height,
                        child: header,
                      )
                    else
                      const SizedBox.shrink(),
                    Expanded(child: navigation),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
