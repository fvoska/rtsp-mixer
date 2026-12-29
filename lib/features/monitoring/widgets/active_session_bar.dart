import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/theme/toy_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../helpers/session_status.dart';
import '../helpers/uptime_format.dart';
import '../providers/audio_player_provider.dart';
import '../providers/session_history_provider.dart';
import '../providers/media_volume_provider.dart';

/// Mini-bar shown above the bottom NavigationBar while monitoring is active
/// and the user is NOT on the Monitor tab. Reassures the parent that audio
/// is still live and offers a one-tap return to the Monitor screen.
///
/// Visibility rule (260514-siv):
///   - hidden if no current session
///   - hidden on the Monitor tab and the landing page
///   - otherwise shown
///
/// The reassuring "Monitoring · uptime" copy is reserved for
/// [SessionStatus.playing]. When a camera is connecting, reconnecting or
/// failed the bar names that state instead — the parent must not be told audio
/// is flowing while it isn't.
class ActiveSessionBar extends ConsumerStatefulWidget {
  const ActiveSessionBar({super.key, required this.hidden});

  /// The tab on screen shows the session itself.
  final bool hidden;

  @override
  ConsumerState<ActiveSessionBar> createState() => _ActiveSessionBarState();
}

class _ActiveSessionBarState extends ConsumerState<ActiveSessionBar> {
  Timer? _tick;
  bool _pulseHi = true;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _pulseHi = !_pulseHi;
      });
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(sessionHistoryProvider).value;
    final authState = ref.watch(authNotifierProvider).value;
    final session = history?.current;
    final resuming = (authState?.resumeMonitoring ?? false) && session == null;
    // Hide on Monitor tab (inline banner takes over there) and when no session
    // is in flight and no resume is pending.
    if (widget.hidden) {
      return const SizedBox.shrink();
    }
    if (session == null && !resuming) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final startedAt = session?.startedAt ?? DateTime.now();
    final uptime = DateTime.now().difference(startedAt);
    final formatted = session == null ? 'resuming…' : formatUptime(uptime);

    // While a session is in flight the bar tracks stream health, not just the
    // clock: only an all-live mix earns "Monitoring · uptime". A pending
    // resume has no player state yet, so it keeps its own "resuming…" copy.
    final status = session == null
        ? SessionStatus.connecting
        : resolveSessionStatus(ref.watch(audioPlayerProvider));
    final healthy = session == null || status.isHealthy;
    final cameras =
        ref.watch(audioPlayerProvider).value?.cameras ?? const [];
    final unheard = session != null &&
        cameras.isNotEmpty &&
        cameras.every((c) => c.isInaudible);
    final lowVolume = ref.watch(lowVolumeProvider);
    // The clock alone would say that all is well.
    final named = unheard ||
        (session != null && cameras.isNotEmpty && lowVolume != null);
    final dress = _BarDress.of(theme, status, healthy: healthy);
    // One blink a second, on the tick that moves the clock along.
    final dim = dress.blinks &&
        !_pulseHi &&
        !MediaQuery.disableAnimationsOf(context) &&
        !ref.watch(settingsProvider.select((s) => s.batterySaverMode));

    final semanticsLabel = session == null
        ? 'Resuming monitoring'
        : healthy
            ? 'Return to monitoring, '
                '${named ? '${monitorTitle(cameras, lowVolume: lowVolume)}, ' : ''}'
                'uptime $formatted'
            : 'Return to monitoring, ${sessionStatusLabel(status)}';

    final bar = Semantics(
      label: semanticsLabel,
      button: true,
      container: true,
      child: Material(
        color: dress.ground,
        shape: RoundedRectangleBorder(borderRadius: dress.corners),
        child: InkWell(
          onTap: () => context.go('/monitoring'),
          borderRadius: dress.corners,
          child: SizedBox(
            height: 48,
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
              child: Row(
                children: [
                  Opacity(
                    opacity: dim ? 0.4 : 1.0,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: dress.dot,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    // The duration ticks every second, so it renders in the
                    // tabular-figure numeric face while the word stays in the
                    // UI face. Same string, same formatting logic — only the
                    // span it sits in changed.
                    child: Text.rich(
                      healthy
                          ? TextSpan(
                              text: named
                                  ? '${monitorTitle(cameras, lowVolume: lowVolume)} · '
                                  : 'Monitoring · ',
                              children: [
                                TextSpan(
                                  text: formatted,
                                  style: dress.numbers(
                                    theme.textTheme.titleSmall,
                                  ),
                                ),
                              ],
                            )
                          // No uptime next to a degraded state: "Reconnecting…
                          // · 6h 12m" reads as six hours of reconnecting.
                          : TextSpan(text: sessionStatusLabel(status)),
                      style: theme.textTheme.titleSmall
                          ?.copyWith(color: dress.words),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.expand_less,
                    color: dress.icon,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return dress.floats
        ? Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 4), child: bar)
        : bar;
  }
}

/// How the theme wants the bar to look.
class _BarDress {
  const _BarDress({
    required this.ground,
    required this.words,
    required this.dot,
    required this.icon,
    required this.corners,
    required this.toy,
  });

  final Color ground;
  final Color words;
  final Color dot;
  final Color icon;
  final BorderRadius corners;
  final bool toy;

  /// Plain has nothing that moves by itself.
  bool get blinks => toy;
  bool get floats => toy;

  factory _BarDress.of(
    ThemeData theme,
    SessionStatus status, {
    required bool healthy,
  }) {
    final toy = theme.extension<ToyColors>();
    if (toy != null) {
      // The desk's display: black, and yellow when something needs attention.
      final words = healthy ? toy.displayInk : ToyColors.black;
      return _BarDress(
        ground: healthy ? toy.display : ToyColors.yellow,
        words: words,
        dot: words,
        icon: words,
        corners: const BorderRadius.all(Radius.circular(16)),
        toy: true,
      );
    }
    final dot = sessionStatusColor(status, theme.statusColors);
    final ink = theme.colorScheme.onSecondaryContainer;
    return _BarDress(
      ground: theme.colorScheme.secondaryContainer,
      words: healthy ? ink : dot,
      dot: dot,
      icon: ink,
      corners: const BorderRadius.vertical(top: Radius.circular(12)),
      toy: false,
    );
  }

  /// Figures that do not shuffle while they count.
  TextStyle? numbers(TextStyle? style) => (toy
          ? style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])
          : AppTypography.tabular(style))
      ?.copyWith(color: words);
}
