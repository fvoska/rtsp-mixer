import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/setup_permissions.dart';
import 'setup_art.dart';
import 'setup_controls.dart';
import 'setup_frame.dart';
import 'setup_style.dart';

/// Step 5, on Android: what the system must allow, each asked when tapped.
class PermissionsStep extends ConsumerStatefulWidget {
  const PermissionsStep({
    super.key,
    required this.place,
    required this.onBack,
    required this.onNext,
  });

  final SetupPlace place;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  ConsumerState<PermissionsStep> createState() => _PermissionsStepState();
}

class _PermissionsStepState extends ConsumerState<PermissionsStep>
    with WidgetsBindingObserver {
  bool _notification = false;
  bool _battery = false;

  /// Asked for here and not given.
  bool _notificationRefused = false;
  bool _batteryRefused = false;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The person may come back from the system's settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final permissions = ref.read(setupPermissionsProvider);
    final notification = await permissions.notificationsAllowed();
    final battery = await permissions.batteryAllowed();
    if (!mounted) return;
    setState(() {
      _notification = notification;
      _battery = battery;
    });
  }

  Future<void> _ask(
    Future<bool> Function() ask,
    void Function(bool refused) answered,
  ) async {
    // Android shows one question at a time.
    if (_asking) return;
    _asking = true;
    final allowed = await ask();
    _asking = false;
    if (!mounted) return;
    setState(() => answered(!allowed));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final style = SetupStyle.watch(context, ref);
    final permissions = ref.read(setupPermissionsProvider);
    return SetupFrame(
      style: style,
      place: widget.place,
      onBack: widget.onBack,
      title: style.isToy ? 'Put the batteries in' : 'Keep it running all night',
      lead: 'Android shuts down quiet apps. Two permissions stop that.',
      art: style.isToy
          ? Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child:
                  BatteriesArt(notification: _notification, battery: _battery),
            )
          : null,
      footer: SetupCta(
        style: style,
        label: _notification && _battery ? 'Continue' : 'Continue anyway',
        onPressed: widget.onNext,
      ),
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: style.rowInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row(
              style,
              title: 'Show a notification',
              text: _notificationRefused && !_notification
                  ? 'Not allowed. The sound may stop, and nothing tells you '
                      'when a room drops. If Android does not ask again, '
                      'allow notifications for Roomtone in its settings.'
                  : 'Keeps the sound alive and tells you if a room drops.',
              allowed: _notification,
              onAllow: () => _ask(permissions.askNotifications,
                  (refused) => _notificationRefused = refused),
            ),
            _row(
              style,
              title: 'Ignore battery limits',
              text: _batteryRefused && !_battery
                  ? 'Not allowed. Android can cut the sound during the '
                      'night, above all when the phone is not charging.'
                  : 'Without it, Android can cut the sound after a while.',
              allowed: _battery,
              onAllow: () => _ask(permissions.askBattery,
                  (refused) => _batteryRefused = refused),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    SetupStyle style, {
    required String title,
    required String text,
    required bool allowed,
    required VoidCallback onAllow,
  }) {
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: style.label(18)),
        const SizedBox(height: 3),
        Text(text, style: style.body(15)),
      ],
    );
    final button = Semantics(
      label: title,
      child: SetupPressable(
        onPressed: allowed ? null : onAllow,
        color: allowed ? Colors.transparent : style.cta,
        radius: style.keyRadius,
        border: allowed
            ? BorderSide(
                color: style.fieldBorder ?? style.line,
                width: style.isToy ? 2 : 1,
              )
            : null,
        focusColor: style.ctaInk.withValues(alpha: 0.2),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 58),
          child: Center(
            widthFactor: 1,
            child: Text(
              allowed ? 'Allowed' : 'Allow',
              style: style.label(16, color: allowed ? null : style.ctaInk),
            ),
          ),
        ),
      ),
    );
    return SetupRow(
      style: style,
      minHeight: 96,
      child: setupStacks(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [words, const SizedBox(height: 10), button],
            )
          : Row(children: [
              Expanded(child: words),
              const SizedBox(width: 14),
              button,
            ]),
    );
  }
}
