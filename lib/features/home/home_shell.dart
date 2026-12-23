import 'package:flutter/material.dart';

import '../../ui/widgets/page_layout.dart';

/// Tells the main pages that saved data may have changed.
class LibraryRefresh extends ChangeNotifier {
  void trigger() => notifyListeners();
}

/// One entry of the main menu.
class HomeDestination {
  final String label;
  final IconData icon;
  final Widget page;

  const HomeDestination({
    required this.label,
    required this.icon,
    required this.page,
  });
}

/// The frame around the whole app: a menu that is always in the same place,
/// at the bottom on phones and at the left on computers, where it shrinks to
/// its icons when the window is narrow.
///
/// Every section keeps its own history, so an album opens inside the section
/// it was reached from and the menu never disappears.
class HomeShell extends StatefulWidget {
  final List<HomeDestination> destinations;
  final WidgetBuilder settingsBuilder;

  /// Triggered when a section is shown again after something else.
  final LibraryRefresh refresh;

  const HomeShell({
    super.key,
    required this.destinations,
    required this.settingsBuilder,
    required this.refresh,
  });

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  int _index = 0;
  bool _settingsOpen = false;

  late final _navigators = [
    for (final _ in widget.destinations) GlobalKey<NavigatorState>(),
  ];
  late final _observers = [
    for (final _ in widget.destinations) _RootObserver(_onRootChanged),
  ];

  NavigatorState get _navigator => _navigators[_index].currentState!;

  void _onRootChanged(bool backAtRoot) {
    if (backAtRoot) widget.refresh.trigger();
    // The observer can run while the widgets are being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// Shows the section at [index]. Choosing the current one goes back to its
  /// first page.
  void select(int index) {
    if (index == _index) {
      _navigator.popUntil((route) => route.isFirst);
      return;
    }
    if (_settingsOpen) _navigator.popUntil((route) => route.isFirst);
    setState(() => _index = index);
    widget.refresh.trigger();
  }

  Future<void> openSettings() async {
    if (_settingsOpen) return;
    setState(() => _settingsOpen = true);
    await _navigator.push(MaterialPageRoute(builder: widget.settingsBuilder));
    if (mounted) setState(() => _settingsOpen = false);
  }

  void _goBack() {
    if (_navigator.canPop()) {
      _navigator.maybePop();
    } else {
      select(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktopLayout(context);
    final sections = IndexedStack(
      // Keeps every section alive when the window changes layout.
      key: const ValueKey('sections'),
      index: _index,
      children: [
        for (final (i, destination) in widget.destinations.indexed)
          HeroMode(
            enabled: i == _index,
            child: Navigator(
              key: _navigators[i],
              observers: [_observers[i]],
              onGenerateRoute: (_) =>
                  MaterialPageRoute(builder: (_) => destination.page),
            ),
          ),
      ],
    );

    return PopScope(
      canPop: _index == 0 && _observers[0].atRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        body: Row(
          children: [
            if (desktop)
              _Sidebar(
                compact: MediaQuery.sizeOf(context).width < fullMenuBreakpoint,
                destinations: widget.destinations,
                selected: _settingsOpen ? null : _index,
                onSelect: select,
                onSettings: openSettings,
              ),
            Expanded(key: const ValueKey('content'), child: sections),
          ],
        ),
        bottomNavigationBar: desktop
            ? null
            : DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border(top: Divider.createBorderSide(context)),
                ),
                child: NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: select,
                  destinations: [
                    for (final destination in widget.destinations)
                      NavigationDestination(
                        icon: Icon(destination.icon),
                        label: destination.label,
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// Follows a section's history to know when its first page is showing.
class _RootObserver extends NavigatorObserver {
  final void Function(bool backAtRoot) onChanged;
  bool atRoot = true;

  _RootObserver(this.onChanged);

  void _update(Route<dynamic>? top) {
    final now = top?.isFirst ?? true;
    if (now == atRoot) return;
    atRoot = now;
    onChanged(now);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // Menus and dialogs do not leave the page.
    if (route is PageRoute) _update(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _update(previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (navigator?.canPop() == false) _update(null);
  }
}

class _Sidebar extends StatelessWidget {
  final bool compact;
  final List<HomeDestination> destinations;
  final int? selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onSettings;

  const _Sidebar({
    required this.compact,
    required this.destinations,
    required this.selected,
    required this.onSelect,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: compact ? 77 : 216,
        padding: EdgeInsets.fromLTRB(16, compact ? 20 : 28, 16, 20),
        decoration: BoxDecoration(
          border: Border(right: Divider.createBorderSide(context)),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('Rate Me!',
                      style: Theme.of(context).textTheme.headlineSmall),
                ),
                const SizedBox(height: 24),
              ],
              for (final (i, destination) in destinations.indexed)
                _SidebarItem(
                  compact: compact,
                  label: destination.label,
                  icon: destination.icon,
                  selected: i == selected,
                  onTap: () => onSelect(i),
                ),
              const Spacer(),
              _SidebarItem(
                compact: compact,
                label: 'Settings',
                icon: Icons.tune,
                selected: selected == null,
                onTap: onSettings,
              ),
            ],
          ),
        ),
      );
}

class _SidebarItem extends StatelessWidget {
  final bool compact;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.compact,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant;

    final item = Semantics(
      label: compact ? label : null,
      selected: selected,
      button: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: selected
              ? theme.colorScheme.surfaceContainerHighest
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: color),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: color,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return compact
        ? Tooltip(message: label, excludeFromSemantics: true, child: item)
        : item;
  }
}
