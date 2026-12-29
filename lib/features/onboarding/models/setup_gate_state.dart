import 'package:flutter/foundation.dart';

import '../../../core/models/app_error.dart';

/// The steps of the first run, in order. [permissions] is left out where the
/// system has none to ask for.
enum SetupStep { look, source, connect, rooms, permissions, soundCheck }

/// Where the sound comes from.
enum SoundSource { unifi, rtsp, phone, microphone }

/// Where the flow opens, and what it should say there.
@immutable
class SetupEntry {
  const SetupEntry(
    this.step, {
    this.address = '',
    this.message,
    this.errorType,
    this.returning = false,
    this.onlyLook = false,
  });

  final SetupStep step;

  /// The console this phone was signed in to, with what it said when it
  /// refused the stored key.
  final String address;
  final String? message;
  final AppErrorType? errorType;

  /// Someone who already uses the app: signing in again leads straight back.
  final bool returning;

  /// Someone who used the app before it had looks. All there is to ask is
  /// which one; after that the app opens.
  final bool onlyLook;
}

enum SetupPhase {
  /// Storage has not answered yet.
  deciding,

  /// The flow stands before the app.
  open,

  /// The app is set up.
  done,

  /// Set up as the microphone for another phone, without a sign-in.
  microphone,
}

/// Where an app that is set up opens.
enum Opening { monitor, landing, microphone }

@immutable
class SetupGateState {
  const SetupGateState(
    this.phase, {
    this.entry = const SetupEntry(SetupStep.look),
    this.opening = Opening.monitor,
  });

  final SetupPhase phase;
  final SetupEntry entry;

  /// Only of interest at the start, in [SetupPhase.done].
  final Opening opening;
}
