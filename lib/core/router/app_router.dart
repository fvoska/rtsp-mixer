import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/about/screens/about_screen.dart';
import '../../features/about/screens/whats_new_screen.dart';
import '../../features/help/screens/help_screen.dart';
import '../../features/landing/screens/landing_screen.dart';
import '../../features/monitoring/providers/session_history_provider.dart';
import '../../features/monitoring/screens/health_summary_screen.dart';
import '../../features/monitoring/screens/log_screen.dart';
import '../../features/monitoring/screens/monitoring_screen.dart';
import '../../features/monitoring/screens/session_log_screen.dart';
import '../../features/monitoring/screens/sessions_list_screen.dart';
import '../../features/onboarding/models/setup_gate_state.dart';
import '../../features/onboarding/providers/setup_gate.dart';
import '../../features/onboarding/screens/setup_screen.dart';
import '../../features/peer/screens/host_screen.dart';
import '../../features/peer/screens/pair_screen.dart';
import '../../features/peer/screens/qr_scan_screen.dart';
import '../../features/settings/screens/appearance_screen.dart';
import '../../features/settings/screens/camera_settings_screen.dart';
import '../../features/settings/screens/listening_settings_screen.dart';
import '../../features/settings/screens/phone_settings_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/settings/screens/start_settings_screen.dart';
import '../widgets/look_page.dart';
import '../../features/transfer/screens/copy_settings_screen.dart';
import '../../features/transfer/screens/scan_settings_screen.dart';
import '../widgets/main_shell.dart';

/// Where [uri] leads instead, or null when it may be shown.
///
/// Follows the setup gate only: the sign-in changes several times during
/// start-up and inside the flow, where nothing must jump.
@visibleForTesting
String? redirectFor(SetupPhase phase, Uri uri,
    {Opening opening = Opening.monitor}) {
  final path = uri.path;
  // What the flow is made of, and the screens it opens on top of itself.
  final inSetup = path == '/help' ||
      path == '/host' ||
      path.startsWith('/pair') ||
      path.startsWith('/copy') ||
      path.startsWith('/welcome');
  switch (phase) {
    case SetupPhase.deciding:
      return path == '/start' ? null : '/start';
    case SetupPhase.open:
      return inSetup ? null : '/welcome';
    case SetupPhase.microphone:
      return inSetup ? null : '/welcome/microphone';
    case SetupPhase.done:
      final again = uri.queryParameters.containsKey('again');
      return switch (path) {
        '/start' => switch (opening) {
            Opening.monitor => '/monitoring',
            Opening.landing => '/landing',
            Opening.microphone => '/landing/microphone',
          },
        '/login' => '/monitoring',
        // Legacy link folded into the idle monitor.
        '/cameras' => '/monitoring',
        '/welcome' when !again => '/monitoring',
        _ => null,
      };
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final root = GlobalKey<NavigatorState>();
  final router = GoRouter(
    initialLocation: '/start',
    refreshListenable: _SetupRefreshNotifier(ref),
    navigatorKey: root,
    redirect: (_, state) {
      final gate = ref.read(setupGateProvider);
      return redirectFor(gate.phase, state.uri, opening: gate.opening);
    },
    routes: [
      // Bare ground until storage has said where to go.
      GoRoute(path: '/start', builder: (_, _) => const Scaffold()),
      // Always redirected; kept for old links.
      GoRoute(path: '/login', redirect: (_, _) => '/welcome'),
      GoRoute(
        path: '/welcome',
        builder: (_, state) => SetupScreen(
          again: state.uri.queryParameters.containsKey('again'),
        ),
        routes: [
          // Under the flow, so that its back button leads to the other
          // sources: a phone set up as a microphone starts here.
          GoRoute(path: 'microphone', builder: (_, _) => const HostScreen()),
        ],
      ),
      // Help lives ABOVE the shell (like /sessions/:id) so it stacks as a
      // normal detail page with its own AppBar + back button, and is
      // reachable both during setup and from inside the app.
      GoRoute(
        path: '/help',
        builder: (_, state) => HelpScreen(
          topic: HelpTopic.values
              .asNameMap()[state.uri.queryParameters['topic']],
        ),
      ),
      // About lives ABOVE the shell (like /help) so it stacks as a normal
      // detail page with its own AppBar + back button.
      GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
      // Pushed over the app by MainShell, once after an update.
      GoRoute(path: '/whats-new', builder: (_, _) => const WhatsNewScreen()),
      // Phone-as-microphone host mode, from Settings. ABOVE the shell.
      GoRoute(path: '/host', builder: (_, _) => const HostScreen()),
      // Monitor side of phone pairing: discovery list, QR scan, manual entry.
      // Settings from and to another phone; also the first run may take them.
      GoRoute(
        path: '/copy',
        builder: (_, _) => const CopySettingsScreen(),
        routes: [
          GoRoute(
            path: 'scan',
            builder: (_, _) => const ScanSettingsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/pair',
        builder: (_, _) => const PairScreen(),
        routes: [
          GoRoute(
            path: 'scan',
            builder: (_, _) => const QrScanScreen(),
          ),
        ],
      ),
      // Session detail lives ABOVE the shell so it stacks like a normal
      // detail page (its own AppBar + back button, no tab bar — standard
      // mobile pattern). Keeping it inside the ShellRoute hid it because
      // MainShell deliberately ignores ShellRoute.builder's `child` to make
      // IndexedStack work for the tab screens.
      GoRoute(
        path: '/sessions/:id',
        pageBuilder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return MaterialPage(
            key: state.pageKey,
            child: _SessionDetailRoute(id: id),
          );
        },
        routes: [
          GoRoute(
            path: 'log',
            builder: (_, state) => _SessionDetailRoute(
                id: state.pathParameters['id'] ?? '', log: true),
          ),
        ],
      ),
      // StatefulShellRoute.indexedStack hosts the four primary tabs. Unlike a
      // plain ShellRoute + hand-rolled IndexedStack, it owns one Navigator per
      // branch and keeps their state alive across router refreshes (the
      // refreshListenable fires during start-up), tab
      // switches, and the rail/bottom-nav breakpoint — so MonitoringScreen is
      // no longer torn down and remounted mid-session. EXCEPTION: /sessions/:id
      // uses a top-level pageBuilder so it stacks ON TOP of the shell.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/landing',
                builder: (_, _) => const LandingScreen(),
                routes: [
                  // Above the tabs, with the landing page behind it: where the
                  // app opens on a phone that is mostly a microphone.
                  GoRoute(
                    path: 'microphone',
                    parentNavigatorKey: root,
                    builder: (_, _) => const HostScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/monitoring',
                builder: (_, _) => const MonitoringScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sessions',
                builder: (_, _) => const SessionsListScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
                // Inside the tab: its bar stays, and tapping the tab leads
                // back to the cards.
                routes: [
                  GoRoute(
                    path: 'appearance',
                    builder: (_, _) => const AppearanceScreen(),
                  ),
                  GoRoute(
                    path: 'listening',
                    builder: (_, _) => const ListeningSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'cameras',
                    builder: (_, _) => const CameraSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'phones',
                    builder: (_, _) => const PhoneSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'start',
                    builder: (_, _) => const StartSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'logs',
                    builder: (_, _) => const LogScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Looks up a session by id from sessionHistoryProvider (current + past).
/// Renders HealthSummaryScreen or a "Session not found" fallback — never crashes.
class _SessionDetailRoute extends ConsumerWidget {
  const _SessionDetailRoute({required this.id, this.log = false});
  final String id;

  /// Its log instead of its summary.
  final bool log;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(sessionHistoryProvider).value;
    final session = history == null
        ? null
        : (history.current?.id == id
            ? history.current
            : history.past.where((s) => s.id == id).firstOrNull);
    if (session == null) {
      return const LookPage(
        title: 'Session',
        children: [LookText('This session is no longer stored.')],
      );
    }
    final running = history?.current?.id == id;
    return log
        ? SessionLogScreen(session: session, running: running)
        : HealthSummaryScreen(session: session, running: running);
  }
}

class _SetupRefreshNotifier extends ChangeNotifier {
  _SetupRefreshNotifier(Ref ref) {
    ref.listen(
      setupGateProvider.select((gate) => gate.phase),
      (_, _) => notifyListeners(),
    );
  }
}
