import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/toy_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/helpers/camera_subtitle.dart';
import '../../cameras/models/protect_camera.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../cameras/providers/hidden_cameras_provider.dart';
import '../../cameras/providers/ordered_cameras_provider.dart';
import '../../cameras/widgets/hidden_cameras_sheet.dart';
import '../../toy/models/channel_dress.dart';
import '../../toy/models/channel_palette.dart';
import '../../toy/providers/channel_dress_provider.dart';
import 'setup_controls.dart';
import 'setup_frame.dart';
import 'setup_style.dart';

/// Step 4: which of the cameras found to listen to.
class RoomsStep extends ConsumerStatefulWidget {
  const RoomsStep({
    super.key,
    required this.place,
    required this.onBack,
    required this.onNext,
    required this.onAddSource,
  });

  final SetupPlace place;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final VoidCallback onAddSource;

  @override
  ConsumerState<RoomsStep> createState() => _RoomsStepState();
}

class _RoomsStepState extends ConsumerState<RoomsStep> {
  /// A console that does not answer leaves the list loading for good.
  static const _patience = Duration(seconds: 15);
  Timer? _waiting;
  bool _late = false;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  void _wait() {
    _late = false;
    _waiting?.cancel();
    _waiting = Timer(_patience, () {
      if (mounted) setState(() => _late = true);
    });
  }

  @override
  void dispose() {
    _waiting?.cancel();
    super.dispose();
  }

  void _refresh() {
    final auth = ref.read(authNotifierProvider).value;
    setState(_wait);
    unawaited(ref
        .read(cameraNotifierProvider.notifier)
        .loadCameras(auth?.host, auth?.remoteHost));
  }

  static bool _canListen(ProtectCamera camera) => cameraTrouble(camera) == null;

  @override
  Widget build(BuildContext context) {
    final style = SetupStyle.watch(context, ref);
    final state = ref.watch(cameraNotifierProvider);
    final cameras = ref.watch(orderedCamerasProvider);
    final selected = state.value?.selectedIds ?? const <String>{};
    final dresses = ref.watchDresses();
    final hasConsole = ref.watch(
        authNotifierProvider.select((a) => a.value?.host != null));
    final chosen = cameras
        .where((c) => _canListen(c) && selected.contains(c.id))
        .length;
    final hidden = ref.watch(hiddenCameraCountProvider);
    // With some hidden, what is listed is not what the console has.
    final onlyConsole = hidden == 0 && cameras.every((c) => c.isUnifi);

    final lead = cameras.isEmpty
        ? hidden > 0
            ? 'Every camera is hidden.'
            : state.isLoading && !_late
            ? 'Looking for cameras.'
            : state.isLoading
                ? 'The console has not sent its cameras yet. Check that this '
                    'phone is still on its network, then refresh.'
                : hasConsole
                    ? 'The console has no cameras to show. Refresh, or add '
                        'another source.'
                    : 'There are no rooms yet. Add a source.'
        : chosen > 2
            ? 'More than two rooms uses more battery.'
            : switch ((onlyConsole, cameras.length)) {
                (true, 1) => 'Your console has one camera.',
                (true, final n) => 'Your console has $n cameras.',
                (false, 1) => 'One room is ready.',
                (false, final n) => '$n rooms to choose from.',
              };

    return SetupFrame(
      style: style,
      place: widget.place,
      onBack: widget.onBack,
      title: 'Which rooms?',
      lead: lead,
      footer: SetupCta(
        style: style,
        label: switch (chosen) {
          0 => 'Pick at least one',
          1 => 'Add 1 room',
          _ => 'Add $chosen rooms',
        },
        onPressed: chosen == 0 ? null : widget.onNext,
      ),
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: style.rowInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (cameras.isEmpty && state.isLoading && !_late)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: CircularProgressIndicator(color: style.link),
                ),
              ),
            for (final (i, camera) in cameras.indexed)
              _room(
                style,
                camera,
                on: selected.contains(camera.id),
                dress: dresses[camera.id] ?? ChannelDress.defaultFor(i),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Wrap(
                spacing: 12,
                children: [
                  SetupLink(
                    label: 'Add another source',
                    icon: Icons.add_rounded,
                    onPressed: widget.onAddSource,
                    textStyle: style.label(16),
                  ),
                  // Only the way back: a first setup has enough to decide.
                  if (hidden > 0)
                    SetupLink(
                      label: hiddenCamerasLabel(hidden),
                      icon: Icons.visibility_outlined,
                      onPressed: () => showHiddenCamerasSheet(context),
                      textStyle: style.label(16),
                    ),
                  if (hasConsole)
                    SetupLink(
                      label: 'Refresh',
                      icon: Icons.refresh_rounded,
                      onPressed: _refresh,
                      textStyle: style.label(16),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _room(
    SetupStyle style,
    ProtectCamera camera, {
    required bool on,
    required ChannelDress dress,
  }) {
    final trouble = cameraTrouble(camera);
    final can = trouble == null;
    final mode = ToyMode.of(context);
    final plastic = can && !on
        ? ChannelPalette.off(dress.plastic, mode, context.toy)
        : ChannelPalette.of(dress.plastic, mode, gone: !can);
    final ink = style.isToy ? plastic.ink : style.ink;
    final name = camera.name?.trim() ?? '';
    final stacked = setupStacks(context);
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name.isEmpty ? 'Unnamed camera' : name,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: style.label(18, color: ink),
        ),
        const SizedBox(height: 2),
        Text(
          trouble != null
              ? cameraTroubleReason(trouble)
              : on
                  ? 'Will listen'
                  : 'Off',
          style: style.body(15, color: ink, height: 1.3),
        ),
      ],
    );
    final fix = SetupLink(
      label: 'Fix this',
      onPressed: () => context.push('/help'),
      textStyle: style.label(15, color: ink),
    );
    return SetupRow(
      key: ValueKey('room-${camera.id}'),
      style: style,
      color: plastic.base,
      edge: plastic.dark,
      toggled: can ? on : null,
      onPressed: can
          ? () =>
              ref.read(cameraNotifierProvider.notifier).toggleCamera(camera.id)
          : null,
      child: can
          ? Row(children: [
              Expanded(child: words),
              const SizedBox(width: 14),
              _Switch(style: style, on: on),
            ])
          : stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [words, fix],
                )
              : Row(children: [
                  Expanded(child: words),
                  const SizedBox(width: 14),
                  fix,
                ]),
    );
  }
}

/// Only drawn: the whole row is the switch.
class _Switch extends StatelessWidget {
  const _Switch({required this.style, required this.on});

  final SetupStyle style;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final time = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 150);
    final (track, knob) = switch ((style.isToy, on)) {
      (true, true) => (const Color(0xFF1A1210), const Color(0xFFFFD25A)),
      (true, false) => (const Color(0x591A1210), const Color(0xFFFFF4E0)),
      (false, true) => (style.cta, style.ground),
      (false, false) => (style.dotOff, style.soft),
    };
    return AnimatedContainer(
      duration: time,
      width: 62,
      height: 34,
      padding: const EdgeInsets.all(3),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(color: knob, shape: BoxShape.circle),
      ),
    );
  }
}
