import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../about/providers/whats_new_provider.dart';
import '../../auth/models/auth_state.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cameras/models/room_group.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../landing/models/start_page.dart';
import '../../peer/providers/peer_host_provider.dart';
import '../models/setup_gate_state.dart';

/// Decides whether the first-run flow stands before the app: once at start
/// from storage, and again when the sign-in is lost. The router follows this
/// and nothing else, so signing in inside the flow does not end it.
class SetupGate extends Notifier<SetupGateState> {
  static const storageKey = 'onboarding_done';

  /// Values under [storageKey]. Absent: this version never ran here.
  static const _finished = 'true';
  static const _begun = 'false';
  static const _microphone = 'microphone';

  /// Set up before there were looks, and not asked for one yet.
  static const _look = 'look';

  /// The question for the look waits for a start without a session.
  bool _lookWaits = false;

  bool _signedIn = false;

  /// A sign-in is being tried; what the auth state says meanwhile is not news.
  bool _trying = false;

  @override
  SetupGateState build() {
    ref.listen(authNotifierProvider, (_, next) => _onAuth(next));
    ref.listen(settingsProvider.select((s) => s.look), (_, _) {
      // Chosen in Settings or copied from another phone: nothing to ask.
      if (!_lookWaits || state.phase != SetupPhase.done) return;
      _lookWaits = false;
      unawaited(_remember(_finished));
    });
    unawaited(_decide());
    return const SetupGateState(SetupPhase.deciding);
  }

  // Deciding ----------------------------------------------------------------

  Future<void> _decide() async {
    try {
      // Finishes only after the wipe that follows a reinstall.
      await ref.read(authNotifierProvider.future);
    } catch (e) {
      appLog('SETUP', 'No answer about the sign-in (continuing): $e');
    }
    if (!ref.mounted) return;
    SetupGateState decided;
    try {
      decided = await _fromStorage();
    } catch (e) {
      appLog('SETUP', 'Could not read how far the setup got: $e');
      decided = _auth?.isAuthenticated ?? false
          ? const SetupGateState(SetupPhase.done)
          : const SetupGateState(SetupPhase.open);
    }
    if (decided.phase == SetupPhase.done) {
      decided = SetupGateState(SetupPhase.done, opening: await _opening());
    }
    if (!ref.mounted) return;
    // Nobody who sets the app up has an older version to compare with.
    if (decided.phase == SetupPhase.open && !decided.entry.onlyLook) {
      _noteVersion();
    }
    appLog('SETUP', '${decided.phase.name} (${decided.entry.step.name}), '
        'opening ${decided.opening.name}');
    _signedIn = _auth?.isAuthenticated ?? false;
    state = decided;
    // Also what brings microphone mode back after a restart.
    ref.listen(peerHostProvider.select((host) => host.isRunning), (was, now) {
      if (now && was != true) _onSharing();
    });
  }

  /// Where to go first. What was running when the app ended goes on, whatever
  /// the settings say; the monitor resumes a session by itself.
  Future<Opening> _opening() async {
    try {
      if (_auth?.resumeMonitoring ?? false) return Opening.monitor;
      final host = await ref.read(storageProvider).loadPeerHostConfig();
      if (host?['autoResume'] == true) return Opening.microphone;
      final settings = ref.read(settingsProvider.notifier);
      await settings.loaded;
      if (!ref.mounted) return Opening.monitor;
      final cameras = ref.read(cameraNotifierProvider.notifier);
      switch (ref.read(settingsProvider).startPage) {
        case StartPage.landing:
          return Opening.landing;
        case StartPage.microphone:
          return Opening.microphone;
        case StartPage.cameras:
          await cameras.chooseGroup(RoomGroup.cameras);
        case StartPage.phones:
          await cameras.chooseGroup(RoomGroup.phones);
      }
    } catch (e) {
      appLog('SETUP', 'Where to open is unknown (monitor it is): $e');
    }
    return Opening.monitor;
  }

  void _noteVersion() =>
      unawaited(ref.read(whatsNewProvider.notifier).noteVersion());

  AuthState? get _auth => ref.read(authNotifierProvider).value;

  Future<SetupGateState> _fromStorage() async {
    final storage = ref.read(storageProvider);
    final flag = await storage.read(storageKey);
    if (!(_auth?.isAuthenticated ?? false)) {
      // Rooms without a sign-in: closed between pairing a phone and saving
      // that this install does without a console.
      if ((await storage.loadManualCameras()).isNotEmpty ||
          (await storage.loadPeerCameras()).isNotEmpty) {
        await ref.read(authNotifierProvider.notifier).skipUnifi();
      }
    }
    final auth = _auth;
    if (auth?.isAuthenticated ?? false) {
      // A session that was running outranks an unfinished setup.
      final listening = auth!.resumeMonitoring &&
          (await storage.loadSelectedCameraIds()).isNotEmpty;
      if (flag == _begun && !listening) {
        return const SetupGateState(
          SetupPhase.open,
          entry: SetupEntry(SetupStep.rooms),
        );
      }
      if (flag == null || flag == _look) {
        // An update. The app looks different now, so that is asked once, but
        // never in the way of a session that picks up again.
        _lookWaits = true;
        if (flag == null) await _remember(_look);
        if (!listening) {
          return const SetupGateState(
            SetupPhase.open,
            entry: SetupEntry(SetupStep.look, onlyLook: true),
          );
        }
      } else if (flag != _finished) {
        await _remember(_finished);
      }
      return const SetupGateState(SetupPhase.done);
    }
    if (flag == _microphone || (flag == null && await _wasMicrophone())) {
      if (flag == null) await _remember(_microphone);
      return const SetupGateState(
        SetupPhase.microphone,
        entry: SetupEntry(SetupStep.source),
      );
    }
    if (flag != _begun) await _remember(_begun);
    return SetupGateState(
      SetupPhase.open,
      // Set up before, but the keyring lost the key: the look is chosen.
      entry: SetupEntry(flag == _finished ? SetupStep.source : SetupStep.look),
    );
  }

  /// Every install has a host config; only a phone that was used as a
  /// microphone has something in it.
  Future<bool> _wasMicrophone() async {
    final config = await ref.read(storageProvider).loadPeerHostConfig();
    final paired = config?['paired'];
    return config?['autoResume'] == true ||
        (paired is List && paired.isNotEmpty);
  }

  Future<void> _remember(String value) async {
    try {
      await ref.read(storageProvider).write(storageKey, value);
    } catch (e) {
      appLog('SETUP', 'Could not save how far the setup got: $e');
    }
  }

  // While the app runs ------------------------------------------------------

  void _onAuth(AsyncValue<AuthState> next) {
    if (_trying || next.isLoading || state.phase == SetupPhase.deciding) return;
    final was = _signedIn;
    _signedIn = next.value?.isAuthenticated ?? false;
    if (!was || _signedIn) return;
    final refused = next.value;
    if (refused?.errorMessage != null) {
      unawaited(_onRefused(refused!));
    } else {
      _onSignedOut();
    }
  }

  void _onSignedOut() {
    appLog('SETUP', 'Signed out');
    _lookWaits = false;
    state = const SetupGateState(
      SetupPhase.open,
      entry: SetupEntry(SetupStep.source),
    );
    unawaited(_remember(_begun));
    // Signing out emptied the storage. Signing in again is no update.
    _noteVersion();
    // The look on screen stays the choice.
    final settings = ref.read(settingsProvider.notifier);
    settings.setLook(ref.read(settingsProvider).look);
  }

  /// The console no longer takes the stored key.
  Future<void> _onRefused(AuthState refused) async {
    final onlyLook = state.entry.onlyLook || _lookWaits;
    final returning = state.phase == SetupPhase.done || onlyLook;
    String? address;
    try {
      address = await ref.read(storageProvider).read('host');
    } catch (e) {
      appLog('SETUP', 'Could not read the console address: $e');
    }
    if (!ref.mounted || _signedIn) return;
    state = SetupGateState(
      SetupPhase.open,
      entry: SetupEntry(
        SetupStep.connect,
        address: address ?? '',
        message: refused.errorMessage,
        errorType: refused.errorType,
        returning: returning,
        onlyLook: onlyLook,
      ),
    );
  }

  void _onSharing() {
    if (state.phase != SetupPhase.open) return;
    if (_signedIn) {
      if (_lookWaits) {
        // Sound goes first; the question comes at another start.
        state = const SetupGateState(SetupPhase.done);
      } else {
        finish();
      }
      return;
    }
    appLog('SETUP', 'Finished: this phone is a microphone');
    state = const SetupGateState(
      SetupPhase.microphone,
      entry: SetupEntry(SetupStep.source),
    );
    unawaited(_remember(_microphone));
  }

  // What the flow does ------------------------------------------------------

  /// A microphone phone becomes something else.
  void begin() {
    if (state.phase != SetupPhase.microphone) return;
    state = SetupGateState(SetupPhase.open, entry: state.entry);
    unawaited(_remember(_begun));
  }

  void finish() {
    _lookWaits = false;
    if (state.phase != SetupPhase.done) {
      appLog('SETUP', 'Finished');
      state = const SetupGateState(SetupPhase.done);
    }
    unawaited(_remember(_finished));
  }

  /// Signs in to a console. Returns null, or the refusal.
  ///
  /// The auth notifier forgets the present sign-in when a new one fails. It is
  /// still in storage, so it is read back from there.
  Future<AuthState?> signIn(String address, String key) async {
    final before = _auth?.isAuthenticated ?? false;
    _trying = true;
    try {
      await ref.read(authNotifierProvider.notifier).login(address, key);
      final after = _auth;
      if (after?.isAuthenticated ?? false) return null;
      if (before) {
        ref.invalidate(authNotifierProvider);
        await ref.read(authNotifierProvider.future);
      }
      return after ?? const AuthState.unauthenticated();
    } catch (e) {
      appLog('SETUP', 'Sign-in failed: $e');
      return AuthState.unauthenticated(errorMessage: '$e');
    } finally {
      _trying = false;
      if (ref.mounted) _signedIn = _auth?.isAuthenticated ?? false;
    }
  }

  /// Rooms that need no console: makes sure the app counts as set up for them.
  Future<void> withoutConsole() async {
    if (_auth?.isAuthenticated ?? false) return;
    await ref.read(authNotifierProvider.notifier).skipUnifi();
  }
}

final setupGateProvider =
    NotifierProvider<SetupGate, SetupGateState>(SetupGate.new);
