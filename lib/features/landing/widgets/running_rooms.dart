import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/theme/toy_theme.dart';
import '../../../core/widgets/look_page.dart';
import '../../cameras/helpers/camera_ordering.dart';
import '../../cameras/providers/ordered_cameras_provider.dart';
import '../../monitoring/helpers/audio_level_meter.dart';
import '../../monitoring/helpers/desk_reading.dart';
import '../../monitoring/models/player_state.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../plain/models/plain_palette.dart';
import '../../plain/models/plain_words.dart';
import '../../plain/widgets/plain_chart.dart';
import '../../plain/widgets/plain_text.dart';
import '../../sessions/widgets/plain_sessions.dart';
import '../../sessions/widgets/session_tap.dart';
import '../../toy/models/channel_mood.dart';
import '../../toy/widgets/toy_channel_label.dart';
import '../../toy/widgets/toy_channel_tape.dart';

List<(CameraAudioState, ChannelMood)> _roomsOf(
  List<CameraAudioState> cameras,
  List<String> order, {
  required double threshold,
  required bool batterySaver,
}) =>
    [
      for (final c in inOrderOf(cameras, order, idOf: (c) => c.cameraId))
        (
          c,
          ChannelMood.of(c, threshold: threshold, batterySaver: batterySaver),
        ),
    ];

({double threshold, bool saver}) _watchSettings(WidgetRef ref) =>
    ref.watch(settingsProvider.select((s) => (
          threshold: s.levelThreshold.isFinite
              ? s.levelThreshold.clamp(0.0, 0.95).toDouble()
              : 0.25,
          saver: s.batterySaverMode,
        )));

/// What [RunningRooms] shows, for a screen reader. Only changes with the words,
/// not with every level.
String? watchSpokenRooms(WidgetRef ref) {
  final settings = _watchSettings(ref);
  final order = ref.watch(roomOrderProvider);
  final spoken = ref.watch(audioPlayerProvider.select((s) => [
        for (final (camera, mood) in _roomsOf(
          s.value?.cameras ?? const [],
          order,
          threshold: settings.threshold,
          batterySaver: settings.saver,
        ))
          '${roomName(camera)}${mood.isHushed ? ', muted' : ''}: ${mood.words}',
      ].join('. ')));
  return spoken.isEmpty ? null : spoken;
}

/// One line for each room of the running session: its name, the bars of the
/// last minute and what is going on, all as on the live monitor. Part of the
/// card, so there is nothing to touch here.
class RunningRooms extends ConsumerWidget {
  const RunningRooms({super.key, required this.alert});

  /// The card is yellow in the toy look: a room needs attention.
  final bool alert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = _watchSettings(ref);
    final rooms = _roomsOf(
      ref.watch(
          audioPlayerProvider.select((s) => s.value?.cameras ?? const [])),
      ref.watch(roomOrderProvider),
      threshold: settings.threshold,
      batterySaver: settings.saver,
    );
    if (rooms.isEmpty) return const SizedBox.shrink();
    final toy = context.isToy;
    return Padding(
      padding: EdgeInsets.only(top: toy ? 8 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (camera, mood) in rooms)
            _Room(
              name: roomName(camera),
              camera: camera,
              mood: mood,
              threshold: settings.threshold,
              look: toy
                  ? _toyLook(context, mood)
                  : _plainLook(context, mood),
            ),
          if (!toy)
            Divider(
              height: 1,
              thickness: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
        ],
      ),
    );
  }

  _RoomLook _toyLook(BuildContext context, ChannelMood mood) {
    final toy = context.toy;
    final ink = alert ? ToyColors.black : toy.displaySoft;
    final bright = alert ? ToyColors.black : toy.displayInk;
    final loud = mood.sound == SoundWord.loud && !mood.muted;
    // On the black display yellow is only the colour of writing, so what wants
    // a look stands on a yellow label. On the yellow one it is bold.
    final label = mood.isAlarm && !alert;
    TextStyle text(Color color, FontWeight weight) =>
        toyText(15, color: color, weight: weight);
    return _RoomLook(
      name: text(ink, FontWeight.w900),
      words: label
          ? text(ToyColors.black, FontWeight.w900)
          : loud
              ? text(bright, FontWeight.w900)
              : text(ink, mood.isGone ? FontWeight.w900 : FontWeight.w800),
      plate: label ? ToyColors.yellow : null,
      line: ink.withValues(alpha: 0.22),
      loudBars: mood.muted ? ink.withValues(alpha: 0.7) : bright,
      quietBars: ink.withValues(alpha: 0.32),
      round: true,
      muted: const MaskingTape(),
    );
  }

  _RoomLook _plainLook(BuildContext context, ChannelMood mood) {
    final c = plainPalette(Theme.of(context), mood);
    final words = mood.isGone
        ? c.header
        : switch (plainStress(mood)) {
            PlainStress.battery => c.warning,
            PlainStress.loud => c.accent,
            PlainStress.none => c.muted,
          };
    return _RoomLook(
      name: plainText(16, color: c.ink, weight: FontWeight.w700),
      words: plainText(15, color: words),
      line: c.line,
      loudBars: mood.muted ? c.muted : c.accent,
      quietBars: c.quiet,
      paper: PlainGround.of(context).page,
      hatch: c.hatch,
      inset: 20,
      // The band a muted channel has at its head.
      muted: DecoratedBox(
        decoration: BoxDecoration(
          color: c.header,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          child: Text('Muted',
              maxLines: 1, style: plainText(13, color: c.headerInk)),
        ),
      ),
    );
  }
}

/// Everything about a line that depends on the look.
class _RoomLook {
  const _RoomLook({
    required this.name,
    required this.words,
    required this.line,
    required this.loudBars,
    required this.quietBars,
    required this.muted,
    this.plate,
    this.paper,
    this.hatch,
    this.inset = 0,
    this.round = false,
  });

  final TextStyle name;
  final TextStyle words;

  /// Behind words that want a look.
  final Color? plate;
  final Color line;
  final Color loudBars;
  final Color quietBars;

  /// The mark of a muted room.
  final Widget muted;

  /// Stripes over [paper] while the room is muted.
  final Color? paper;
  final Color? hatch;
  final double inset;
  final bool round;
}

class _Room extends StatelessWidget {
  const _Room({
    required this.name,
    required this.camera,
    required this.mood,
    required this.threshold,
    required this.look,
  });

  static const _gap = 12.0, _barsHeight = 24.0, _barCount = 24;

  final String name;
  final CameraAudioState camera;
  final ChannelMood mood;
  final double threshold;
  final _RoomLook look;

  @override
  Widget build(BuildContext context) {
    final metered = mood.isLive && !mood.resting;
    final big = hasBigText(context);
    final title = Text(
      name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: look.name,
    );
    final Widget line;
    if (big) {
      line = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          title,
          Wrap(
            spacing: _gap,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (mood.isHushed) look.muted,
              _words(metered ? mood.shortWords : mood.words),
            ],
          ),
          if (metered) _bars(),
        ],
      );
    } else if (metered) {
      line = Row(
        spacing: _gap,
        children: [
          Expanded(child: title),
          Expanded(child: _bars(mark: mood.isHushed ? look.muted : null)),
          // As wide for every word, or the bars would jump with the sound.
          SizedBox(
            width: _wordsWidth(context),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _words(mood.shortWords),
              ),
            ),
          ),
        ],
      );
    } else {
      line = Row(
        spacing: _gap,
        children: [
          Expanded(child: title),
          if (mood.isHushed) look.muted,
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _words(mood.words, end: true),
            ),
          ),
        ],
      );
    }

    final hatch = look.hatch, paper = look.paper;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: look.line))),
      child: Stack(
        children: [
          if (hatch != null && paper != null)
            Positioned.fill(child: PlainPaper(paper: paper, hatch: hatch)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: look.inset, vertical: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _barsHeight),
              child: big ? line : Center(heightFactor: 1, child: line),
            ),
          ),
        ],
      ),
    );
  }

  Widget _words(String words, {bool end = false}) {
    final text = Text(
      words,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: end ? TextAlign.end : TextAlign.start,
      style: look.words,
    );
    final plate = look.plate;
    return plate == null
        ? text
        : DecoratedBox(
            decoration: BoxDecoration(
              color: plate,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 3),
              child: text,
            ),
          );
  }

  /// Room for the longest words a room with bars can have.
  double _wordsWidth(BuildContext context) {
    final words = PlainMeasure.of(context)('Some noise', look.words);
    return words.size.width.ceilToDouble() + 4;
  }

  /// [mark] takes the place of the oldest bars, so that the others stay where
  /// they are in every room.
  Widget _bars({Widget? mark}) => LayoutBuilder(builder: (context, box) {
        final bars = RoomBars(
          values: levelBars(camera.levelHistory, _barCount,
              total: camera.levelSamples),
          step: box.maxWidth / _barCount,
          threshold: threshold,
          loud: look.loudBars,
          quiet: look.quietBars,
          round: look.round,
        );
        return SizedBox(
          height: _barsHeight,
          child: mark == null
              ? bars
              : Row(
                  spacing: 8,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                          maxWidth: math.max(0, box.maxWidth - 8)),
                      child: FittedBox(fit: BoxFit.scaleDown, child: mark),
                    ),
                    Expanded(child: bars),
                  ],
                ),
        );
      });
}

/// The last minute of a room in a line of text. The newest bar is at the right
/// edge; those that do not fit are left out at the left.
class RoomBars extends StatelessWidget {
  const RoomBars({
    super.key,
    required this.values,
    required this.step,
    required this.threshold,
    required this.loud,
    required this.quiet,
    this.round = false,
  });

  /// See [levelBars].
  final List<double?> values;

  /// From one bar to the next.
  final double step;
  final double threshold;
  final Color loud;
  final Color quiet;
  final bool round;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _BarsPainter(this)),
      );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.bars);

  final RoomBars bars;

  @override
  void paint(Canvas canvas, Size size) {
    final step = bars.step, values = bars.values;
    if (size.isEmpty || !step.isFinite || step <= 0) return;
    final paint = Paint();
    final width = math.max(1.0, step - 1.6);
    for (var i = values.length - 1; i >= 0; i--) {
      final left = size.width - (values.length - i) * step;
      if (left < -0.5) break;
      final value = values[i];
      if (value == null) continue;
      final height = math.max(3.0, value * size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, size.height - height, width, height),
          Radius.circular(bars.round ? 2 : 0),
        ),
        paint..color = value > bars.threshold ? bars.loud : bars.quiet,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      bars.step != old.bars.step ||
      bars.threshold != old.bars.threshold ||
      bars.loud != old.bars.loud ||
      bars.quiet != old.bars.quiet ||
      !listEquals(bars.values, old.bars.values);
}
