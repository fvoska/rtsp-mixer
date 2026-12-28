import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/widgets/look_page.dart';
import '../../../core/widgets/scan_code.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../monitoring/providers/audio_player_provider.dart';
import '../../monitoring/providers/session_history_provider.dart';
import '../models/settings_bundle.dart';
import '../services/settings_transfer.dart';
import '../widgets/take_over_dialog.dart';

/// Settings from this phone to another one and back, as QR codes or a file.
class CopySettingsScreen extends ConsumerStatefulWidget {
  const CopySettingsScreen({super.key});

  @override
  ConsumerState<CopySettingsScreen> createState() => _CopySettingsScreenState();
}

class _CopySettingsScreenState extends ConsumerState<CopySettingsScreen> {
  static const _turn = Duration(milliseconds: 900);
  static const _fileName = 'roomtone-settings.json';

  bool _withCameras = true;

  /// The codes on screen; none until someone asks for them.
  List<String> _codes = const [];
  int _shown = 0;

  /// Pictures that would take too many codes.
  bool _leftOut = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _hide() {
    _timer?.cancel();
    setState(() => _codes = const []);
  }

  Future<void> _show() async {
    try {
      final bundle = await ref
          .read(settingsTransferProvider)
          .collect(withCameras: _withCameras);
      if (!mounted) return;
      _timer?.cancel();
      final made = BundleCodes.forScreen(bundle);
      setState(() {
        _codes = made.codes;
        _leftOut = made.leftOut;
        _shown = 0;
      });
      if (_codes.length > 1) {
        _timer = Timer.periodic(_turn, (_) {
          setState(() => _shown = (_shown + 1) % _codes.length);
        });
      }
    } catch (e) {
      _failed('show the code', e);
    }
  }

  Future<void> _save() async {
    try {
      final bundle = await ref
          .read(settingsTransferProvider)
          .collect(withCameras: _withCameras);
      final at = await FilePicker.saveFile(
        dialogTitle: 'Save settings',
        fileName: _fileName,
        bytes: bundle.toFile(),
        mimeType: 'application/json',
      );
      if (at != null) _say('Settings saved');
    } catch (e) {
      _failed('save the file', e);
    }
  }

  Future<void> _scan() async {
    final bundle = await context.push<SettingsBundle?>('/copy/scan');
    if (bundle != null && mounted) await takeOverSettings(context, ref, bundle);
  }

  Future<void> _open() async {
    try {
      final file = await FilePicker.pickFile(dialogTitle: 'Open settings');
      if (file == null) return;
      final size = await file.length();
      final bundle = size != null && size > SettingsBundle.maxBytes
          ? null
          : SettingsBundle.tryParse(await file.readAsBytes());
      if (!mounted) return;
      if (bundle == null) {
        _say('That is not a settings file of Roomtone.');
        return;
      }
      await takeOverSettings(context, ref, bundle);
    } catch (e) {
      _failed('open the file', e);
    }
  }

  void _failed(String what, Object error) {
    appLog('SETTINGS', 'Could not $what: $error');
    _say('Could not $what. Logs has the details.');
  }

  void _say(String words) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(words)));
  }

  @override
  Widget build(BuildContext context) {
    // Watched, so that the buttons wake up when a session ends.
    ref.watch(audioPlayerProvider
        .select((s) => s.value?.cameras.isNotEmpty ?? false));
    ref.watch(
        sessionHistoryProvider.select((s) => s.value?.current != null));
    final listening = ref.watch(settingsTransferProvider).isListening;
    final hasPhones = ref.watch(cameraNotifierProvider
        .select((s) => s.value?.hasPeerCameras ?? false));
    return LookPage(
      title: 'Copy settings',
      children: [
        const LookText(
          'For the phone of your partner or a new one of your own: the look, '
          'the order of the rooms and how they are dressed up, and how the '
          'app listens.',
        ),
        LookGroup(
          title: 'From this phone',
          note: hasPhones
              ? 'Phones that serve as a microphone are not included. Pair them '
                  'with the other phone as well.'
              : null,
          children: [
            SwitchListTile(
              title: const Text('Include your cameras'),
              subtitle: Text(_withCameras
                  ? 'With the console’s API key and camera passwords, not '
                      'encrypted. Whoever gets the code or the file can '
                      'listen in.'
                  : 'The other phone has to be connected to the cameras '
                      'itself.'),
              value: _withCameras,
              onChanged: (value) {
                _hide();
                setState(() => _withCameras = value);
              },
            ),
            if (_codes.isNotEmpty) _code(context),
          ],
        ),
        LookInset(
          bottom: 12,
          child: _codes.isEmpty
              ? FilledButton.icon(
                  onPressed: _show,
                  icon: const Icon(Icons.qr_code_2_rounded),
                  label: const Text('Show QR code'),
                )
              : OutlinedButton.icon(
                  onPressed: _hide,
                  icon: const Icon(Icons.visibility_off_outlined),
                  label: const Text('Hide QR code'),
                ),
        ),
        LookInset(
          child: OutlinedButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_alt_rounded),
            label: const Text('Save to a file'),
          ),
        ),
        LookGroup(
          title: 'To this phone',
          children: [
            LookLine(listening
                ? 'Stop listening first: other settings would cut the sound '
                    'off.'
                : 'You see what is in them before anything changes.'),
          ],
        ),
        LookInset(
          bottom: 12,
          child: FilledButton.icon(
            onPressed: listening ? null : _scan,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Scan QR code'),
          ),
        ),
        LookInset(
          child: OutlinedButton.icon(
            onPressed: listening ? null : _open,
            icon: const Icon(Icons.folder_open_rounded),
            label: const Text('Open a file'),
          ),
        ),
      ],
    );
  }

  Widget _code(BuildContext context) {
    final several = _codes.length > 1;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        spacing: 12,
        children: [
          LayoutBuilder(
            builder: (context, box) => ScanCode(
              _codes[_shown],
              label: 'QR code with your settings',
              failure: 'Too much for a QR code. Save a file instead.',
              size: (box.maxWidth - 32).clamp(120.0, 340.0),
            ),
          ),
          if (_leftOut)
            const LookText(
              'Your own pictures are too much for the codes and stay behind. '
              'A file has them all.',
            ),
          Text(
            several
                ? 'Code ${_shown + 1} of ${_codes.length}. They change by '
                    'themselves: keep the other phone pointed here until it '
                    'has all of them.'
                : 'Scan it with the other phone: Settings, Copy settings, '
                    'Scan QR code.',
            textAlign: TextAlign.center,
            style: lookSoft(context),
          ),
        ],
      ),
    );
  }
}
