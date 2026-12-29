import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/look/app_look.dart';
import '../../../core/providers/settings_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../backup/providers/google_backup_provider.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../transfer/models/settings_bundle.dart';
import '../../transfer/widgets/take_over_dialog.dart';
import '../models/setup_gate_state.dart';
import '../providers/setup_gate.dart';
import '../services/setup_permissions.dart';
import '../services/setup_snapshot.dart';
import '../services/sound_check.dart';
import '../widgets/connect_step.dart';
import '../widgets/look_step.dart';
import '../widgets/permissions_step.dart';
import '../widgets/rooms_step.dart';
import '../widgets/setup_frame.dart' show SetupPlace;
import '../widgets/setup_style.dart';
import '../widgets/sound_check_step.dart';
import '../widgets/source_step.dart';

/// The first run in six steps. Holds where the person is; every step does its
/// work through the notifiers the app itself uses.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key, this.again = false});

  /// Opened over the running app from Settings; see `showSetupAgain`.
  final bool again;

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final _fields = ConnectFields();
  SetupStep _step = SetupStep.look;
  SoundSource _source = SoundSource.unifi;

  /// Not null while someone is asked to sign in once more.
  SetupEntry? _refused;
  SetupSnapshot? _before;

  /// Only the look is left to choose; see [SetupEntry.onlyLook].
  bool _onlyLook = false;
  bool _pairing = false;

  @override
  void initState() {
    super.initState();
    if (!widget.again) {
      _enter(ref.read(setupGateProvider).entry);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.again) {
      _before ??= SetupSnapshot.take(ProviderScope.containerOf(context));
    }
  }

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  void _enter(SetupEntry entry) {
    _step = entry.step;
    _onlyLook = entry.onlyLook;
    _refused = null;
    if (entry.step == SetupStep.connect) {
      _source = SoundSource.unifi;
      _refused = entry;
      _fields.key.clear();
      if (entry.address.isNotEmpty) _fields.address.text = entry.address;
    }
  }

  // Getting around ----------------------------------------------------------

  List<SetupStep> get _steps => [
        for (final step in SetupStep.values)
          if (step != SetupStep.permissions ||
              ref.read(setupPermissionsProvider).needed)
            step,
      ];

  SetupPlace get _place {
    final steps = _steps;
    return (number: steps.indexOf(_step) + 1, total: steps.length);
  }

  void _go(SetupStep step) {
    if (step == _step || !mounted) return;
    _leaveCheck();
    setState(() {
      _step = step;
      if (step != SetupStep.connect) _refused = null;
    });
  }

  /// Any way out of the check but "Start listening" ends its session.
  void _leaveCheck() {
    if (_step == SetupStep.soundCheck) {
      unawaited(ref.read(soundCheckProvider).end());
    }
  }

  bool get _isFirst => _step == SetupStep.look;

  void _back() {
    switch (_step) {
      case SetupStep.look:
        _close();
      case SetupStep.source:
        _go(SetupStep.look);
      case SetupStep.connect:
        _go(SetupStep.source);
      case SetupStep.rooms:
        // Only the console's form still says something; a camera was added
        // and a phone was paired on its own screen.
        _go(_connected && _source == SoundSource.unifi
            ? SetupStep.connect
            : SetupStep.source);
      case SetupStep.permissions:
        _go(SetupStep.rooms);
      case SetupStep.soundCheck:
        _go(ref.read(setupPermissionsProvider).needed
            ? SetupStep.permissions
            : SetupStep.rooms);
    }
  }

  /// Signed in on this visit, so step 3 is where the person came from.
  bool _connected = false;

  /// Back to the app, as it was.
  void _close() {
    final before = _before;
    if (before == null) return;
    context.pop();
    unawaited(before.restore());
  }

  // Steps -------------------------------------------------------------------

  void _pickLook(AppLook look) {
    ref.read(settingsProvider.notifier).setLook(look);
    final signedIn =
        ref.read(authNotifierProvider).value?.isAuthenticated ?? false;
    if (_onlyLook && signedIn) return _finish();
    _go(SetupStep.source);
  }

  Future<void> _pickSource(SoundSource source) async {
    if (source == SoundSource.microphone) {
      if (widget.again) {
        unawaited(context.push('/host'));
      } else {
        context.go('/welcome/microphone');
      }
      return;
    }
    if (!widget.again) ref.read(setupGateProvider.notifier).begin();
    if (source == SoundSource.phone) return _pairPhone();
    setState(() => _source = source);
    _go(SetupStep.connect);
  }

  /// Addresses of the paired phones. A phone that is paired again gets a new
  /// one, because the token in it changes.
  Set<String?> _phones() => {
        for (final c
            in ref.read(cameraNotifierProvider).value?.cameras ?? const [])
          if (c.isPeer) c.defaultStreamUrl,
      };

  Future<void> _pairPhone() async {
    if (_pairing) return;
    _pairing = true;
    try {
      final before = _phones();
      await context.push('/pair');
      if (!mounted || _phones().difference(before).isEmpty) return;
      await ref.read(setupGateProvider.notifier).withoutConsole();
      if (!mounted) return;
      _source = SoundSource.phone;
      _go(SetupStep.rooms);
    } catch (e) {
      appLog('SETUP', 'Pairing did not finish: $e');
    } finally {
      _pairing = false;
    }
  }

  /// Settings of another phone, with its cameras if it gave them.
  Future<void> _copy() async {
    try {
      final bundle = await context.push<SettingsBundle?>('/copy/scan');
      if (bundle == null || !mounted) return;
      if (!await takeOverSettings(context, ref, bundle)) return;
      _tookOver(bundle);
    } catch (e) {
      appLog('SETUP', 'Copying settings did not finish: $e');
    }
  }

  /// Settings from a backup in the person's Google account.
  Future<void> _restore() async {
    try {
      final bundle = await context.push<SettingsBundle?>('/backup/restore');
      if (bundle != null) _tookOver(bundle);
    } catch (e) {
      appLog('SETUP', 'Restoring settings did not finish: $e');
    }
  }

  void _tookOver(SettingsBundle bundle) {
    if (!mounted || bundle.access == null) return;
    if (!widget.again) ref.read(setupGateProvider.notifier).begin();
    _go(SetupStep.rooms);
  }

  void _onConnected() {
    if (_refused?.returning ?? false) {
      return _onlyLook ? _go(SetupStep.look) : _finish();
    }
    if (_source == SoundSource.unifi) {
      _connected = true;
    } else {
      _fields.clearCamera();
    }
    _go(SetupStep.rooms);
  }

  void _finish() {
    ref.read(soundCheckProvider).keep();
    ref.read(setupGateProvider.notifier).finish();
    context.go('/monitoring');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(setupGateProvider, (was, now) {
      // The sign-in was lost while the flow is on screen.
      if (now.phase != SetupPhase.open || identical(was?.entry, now.entry)) {
        return;
      }
      _leaveCheck();
      setState(() => _enter(now.entry));
    });
    final style = SetupStyle.watch(context, ref);
    final dark = _isFirst ||
        ThemeData.estimateBrightnessForColor(style.ground) == Brightness.dark;
    return PopScope(
      canPop: _isFirst && _before == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: KeyedSubtree(key: ValueKey(_step), child: _content()),
      ),
    );
  }

  Widget _content() => switch (_step) {
        SetupStep.look => LookStep(
            onPick: _pickLook,
            updated: _onlyLook,
            onBack: _before == null ? null : _close,
          ),
        SetupStep.source => SourceStep(
            place: _place,
            onBack: _back,
            onPick: _pickSource,
            onRooms: () => _go(SetupStep.rooms),
            onCopy: _copy,
            onRestore: ref.watch(
                    googleBackupProvider.select((s) => s.available))
                ? _restore
                : null,
          ),
        SetupStep.connect => ConnectStep(
            key: ValueKey((_source, _refused)),
            place: _place,
            source: _source,
            fields: _fields,
            entry: _refused,
            onBack: _back,
            onConnected: _onConnected,
          ),
        SetupStep.rooms => RoomsStep(
            place: _place,
            onBack: _back,
            onNext: () => _go(_steps[_steps.indexOf(SetupStep.rooms) + 1]),
            onAddSource: () => _go(SetupStep.source),
          ),
        SetupStep.permissions => PermissionsStep(
            place: _place,
            onBack: _back,
            onNext: () => _go(SetupStep.soundCheck),
          ),
        SetupStep.soundCheck => SoundCheckStep(
            place: _place,
            onBack: _back,
            onDone: _finish,
          ),
      };
}
