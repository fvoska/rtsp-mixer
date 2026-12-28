import 'package:flutter/material.dart';

import '../../monitoring/models/player_state.dart';
import '../models/channel_contract.dart';
import '../models/channel_dress.dart';

/// One room of the toy mixing desk. Fills the size it is given.
///
/// STUB: replaced by the channel agent. The constructor is the contract.
class ToyChannel extends StatelessWidget {
  const ToyChannel({
    super.key,
    required this.camera,
    required this.form,
    required this.dress,
    required this.actions,
    this.levelThreshold = 0.25,
    this.batterySaver = false,
    this.pictureOn = false,
  });

  final CameraAudioState camera;
  final ChannelForm form;
  final ChannelDress dress;
  final RoomActions actions;
  final double levelThreshold;
  final bool batterySaver;

  /// The room's picture is on screen: standing channels leave out the speaker
  /// so the fader keeps its length, and the menu says "Hide video".
  final bool pictureOn;

  @override
  Widget build(BuildContext context) => Text(camera.cameraName);
}
