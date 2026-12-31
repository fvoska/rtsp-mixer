import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/about/providers/whats_new_provider.dart';
import '../../features/monitoring/widgets/active_session_bar.dart';
import '../providers/settings_provider.dart';
import 'look_icons.dart';
import 'update_banner.dart';

/// Width at which we swap the bottom NavigationBar for a side NavigationRail.
/// 600dp is the canonical Material 3 "compact → medium" breakpoint.
const double _kRailBreakpoint = 600;

/// The tabs in branch order.
const _tabs = [
  (LookGlyph.landing, 'Home'),
  (LookGlyph.monitor, 'Monitor'),
  (LookGlyph.sessions, 'Sessions'),
  (LookGlyph.settings, 'Settings'),
];

/// Top-level shell hosting the four primary tabs.
///
/// Backed by go_router's [StatefulShellRoute.indexedStack]: the injected
/// [navigationShell] owns one Navigator per branch (each keyed with a
/// GlobalKey) and keeps their state alive across router refreshes — the auth
/// `refreshListenable` fires several times during start-up — as well as tab
/// switches and the rail/bottom-nav breakpoint. MonitoringScreen's audio
/// pipeline, video controllers, and State are therefore never torn down by
/// navigation, unlike the previous hand-rolled ShellRoute + IndexedStack.
///
/// Layout:
/// - Width < 600dp → bottom NavigationBar (phone)
/// - Width ≥ 600dp → collapsible NavigationRail at the leading edge
///
/// Routing contract (branch index):
/// - `/landing` → 0
/// - `/monitoring` → 1
/// - `/sessions` → 2
/// - `/settings` → 3
/// - `/sessions/:id` is NOT a branch — it stacks ON TOP of the shell via a
///   top-level `MaterialPage` pageBuilder (its own AppBar + back button).
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, required this.navigationShell});

  /// The stateful shell created by [StatefulShellRoute.indexedStack]; renders
  /// the active branch and exposes [StatefulNavigationShell.goBranch].
  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  /// User-controlled rail expansion (icon-only vs icon+label). Applies only
  /// when the rail is shown (width ≥ _kRailBreakpoint).
  bool _railExtended = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showWhatsNew());
  }

  /// Over the app rather than before it: whoever does not care is one tap away
  /// from the rooms, which are loading meanwhile.
  Future<void> _showWhatsNew() async {
    if (!mounted) return;
    if (await ref.read(whatsNewProvider.notifier).take() && mounted) {
      GoRouter.of(context).push('/whats-new');
    }
  }

  /// Switch to branch [index]. Tapping the already-selected tab pops that
  /// branch back to its initial location — standard bottom-nav behaviour.
  void _goBranch(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = widget.navigationShell.currentIndex;
    final look = ref.watch(settingsProvider.select((s) => s.look));
    final useRail = MediaQuery.sizeOf(context).width >= _kRailBreakpoint;

    final body = Column(
      children: [
        Expanded(child: widget.navigationShell),
        // Bottom of the column, not the top: each branch screen owns its own
        // Scaffold/AppBar, so a top strip would float above those app bars
        // and under the status bar in the bottom-nav layout. The bottom is
        // already this shell's home for cross-tab furniture and needs no
        // SafeArea handling in either the NavigationBar or the rail branch.
        // Unlike ActiveSessionBar it shows on all four tabs, so it takes no
        // selectedIndex. It hides itself when there is no update.
        const UpdateBanner(),
        // ActiveSessionBar sits at the bottom of the body column. On phones it
        // visually floats just above the NavigationBar; on tablet/desktop it
        // floats at the bottom of the main content area, next to the rail.
        // The widget hides itself when no session is running or the user is
        // already on the Monitor tab, or on the landing page, which shows the
        // session itself.
        ActiveSessionBar(hidden: selectedIndex <= 1),
      ],
    );

    if (!useRail) {
      return Scaffold(
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: _goBranch,
          destinations: [
            for (final (glyph, label) in _tabs)
              NavigationDestination(
                icon: LookIcon(glyph, look: look),
                label: label,
              ),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            NavigationRail(
              // Half a screen, held sideways, is too low for all tabs.
              scrollable: true,
              extended: _railExtended,
              selectedIndex: selectedIndex,
              onDestinationSelected: _goBranch,
              labelType: _railExtended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.selected,
              leading: _RailToggle(
                extended: _railExtended,
                onPressed: () =>
                    setState(() => _railExtended = !_railExtended),
              ),
              destinations: [
                for (final (glyph, label) in _tabs)
                  NavigationRailDestination(
                    icon: LookIcon(glyph, look: look),
                    label: Text(label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// Hamburger/close icon at the top of the rail that toggles between
/// icon-only (collapsed) and icon+label (extended) layouts.
class _RailToggle extends StatelessWidget {
  const _RailToggle({required this.extended, required this.onPressed});

  final bool extended;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(extended ? Icons.menu_open : Icons.menu);
    if (extended) {
      // When the rail is extended, align the toggle with the destination
      // labels so the chevron sits at the leading edge of the wider rail.
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: IconButton(
            icon: icon,
            tooltip: 'Collapse navigation',
            onPressed: onPressed,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: IconButton(
        icon: icon,
        tooltip: 'Expand navigation',
        onPressed: onPressed,
      ),
    );
  }
}
