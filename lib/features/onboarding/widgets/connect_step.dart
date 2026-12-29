import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/models/app_error.dart';
import '../../../core/providers/settings_provider.dart';
import '../../auth/providers/auth_provider.dart' show normalizeHostInput;
import '../../cameras/providers/camera_provider.dart';
import '../helpers/rtsp_address.dart';
import '../models/refusal_words.dart';
import '../models/setup_gate_state.dart';
import '../providers/setup_gate.dart';
import 'connection_log.dart';
import 'setup_art.dart';
import 'setup_controls.dart';
import 'setup_field.dart';
import 'setup_frame.dart';
import 'setup_style.dart';

/// What was typed on step 3. Outlives the step, so going back and forth
/// keeps it.
class ConnectFields {
  final address = TextEditingController();
  final key = TextEditingController();
  final name = TextEditingController();
  final stream = TextEditingController();
  final remote = TextEditingController();

  void clearCamera() {
    name.clear();
    stream.clear();
    remote.clear();
  }

  void dispose() {
    for (final c in [address, key, name, stream, remote]) {
      c.dispose();
    }
  }
}

/// Step 3: the console, or the address of any other camera. Phones are paired
/// on their own screens.
class ConnectStep extends ConsumerStatefulWidget {
  const ConnectStep({
    super.key,
    required this.place,
    required this.source,
    required this.fields,
    required this.onBack,
    required this.onConnected,
    this.entry,
  });

  final SetupPlace place;
  final SoundSource source;
  final ConnectFields fields;
  final VoidCallback onBack;
  final VoidCallback onConnected;

  /// Why someone who was signed in is asked again.
  final SetupEntry? entry;

  @override
  ConsumerState<ConnectStep> createState() => _ConnectStepState();
}

class _ConnectStepState extends ConsumerState<ConnectStep> {
  final _form = GlobalKey<FormState>();
  final _addressFocus = FocusNode();
  final _keyFocus = FocusNode();
  bool _busy = false;
  String? _addressError;
  String? _keyError;

  bool get _isConsole => widget.source == SoundSource.unifi;

  /// On a phone the keyboard would hide the step before it was read.
  bool get _desktop => switch (defaultTargetPlatform) {
        TargetPlatform.linux ||
        TargetPlatform.macOS ||
        TargetPlatform.windows =>
          true,
        _ => false,
      };

  @override
  void initState() {
    super.initState();
    if (widget.entry case final entry?) {
      final words = refusalWords(
        type: entry.errorType,
        message: entry.message,
        address: entry.address,
      );
      _addressError = words.address;
      _keyError = words.key;
    }
  }

  @override
  void dispose() {
    _addressFocus.dispose();
    _keyFocus.dispose();
    super.dispose();
  }

  void _clearErrors() {
    if (_addressError == null && _keyError == null) return;
    setState(() => _addressError = _keyError = null);
  }

  Future<void> _submit() async {
    if (_busy) return;
    _clearErrors();
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    var connected = false;
    try {
      connected = await (_isConsole ? _signIn() : _addCamera());
    } catch (e) {
      appLog('SETUP', 'Could not connect: $e');
      if (mounted) {
        setState(() => _addressError = 'That did not work. Try again.');
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (connected) widget.onConnected();
  }

  Future<bool> _signIn() async {
    final fields = widget.fields;
    final address =
        normalizeHostInput(fields.address.text) ?? fields.address.text.trim();
    final refused = await ref
        .read(setupGateProvider.notifier)
        .signIn(address, fields.key.text.trim());
    if (refused == null) return true;
    if (!mounted) return false;
    final words = refusalWords(
      type: refused.errorType ?? AppErrorType.unknown,
      message: refused.errorMessage,
      address: address,
    );
    setState(() {
      _addressError = words.address;
      _keyError = words.key;
    });
    // After the frame that enables the fields again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (_keyError != null ? _keyFocus : _addressFocus).requestFocus();
    });
    return false;
  }

  Future<bool> _addCamera() async {
    final fields = widget.fields;
    final cameras = ref.read(cameraNotifierProvider.notifier);
    await ref.read(setupGateProvider.notifier).withoutConsole();
    await cameras.addManualCamera(
      url: fields.stream.text,
      name: fields.name.text,
      remoteUrl: fields.remote.text,
    );
    return true;
  }

  static String? _required(String? value) =>
      (value?.trim() ?? '').isEmpty ? 'Fill this in' : null;

  static String? _stream(String? value) {
    if ((value?.trim() ?? '').isEmpty) return 'Fill this in';
    return validateRtspAddress(value) == null
        ? null
        : 'An address starts with rtsp:// or rtsps://';
  }

  @override
  Widget build(BuildContext context) {
    final style = SetupStyle.watch(context, ref);
    final still =
        ref.watch(settingsProvider.select((s) => s.batterySaverMode));
    return SetupFrame(
      style: style,
      place: widget.place,
      onBack: widget.onBack,
      title: _isConsole ? 'Connect your console' : 'Add your camera',
      lead: _isConsole
          ? 'This phone and the console need to be on the same network.'
          : 'Any camera with an RTSP address works.',
      art: style.isToy
          ? Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: PlugArt(still: still),
            )
          : null,
      footer: SetupCta(
        style: style,
        busy: _busy,
        label: switch ((_isConsole, _busy)) {
          (true, false) => 'Connect',
          (true, true) => 'Connecting',
          (false, false) => 'Add camera',
          (false, true) => 'Adding',
        },
        onPressed: _submit,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: SetupStyle.gutter),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._isConsole ? _console(style) : _camera(style),
              Text(
                _isConsole
                    ? 'In Protect, open Settings, then Integrations, and '
                        'create a key. Protect shows it only once.'
                    : 'The address is in your camera’s own app. There are '
                        'steps for Reolink and Tapo.',
                style: style.body(15, color: style.soft, height: 1.5),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: SetupLink(
                  label: 'Show me how',
                  flush: true,
                  onPressed: () => context.push('/help'),
                  textStyle: style.label(15, color: style.link),
                ),
              ),
              if (_isConsole) ConnectionLog(style: style),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _spaced(List<Widget> fields) => [
        for (final field in fields) ...[field, const SizedBox(height: 14)],
      ];

  List<Widget> _console(SetupStyle style) => _spaced([
        SetupField(
          style: style,
          label: 'Console address',
          hint: '192.168.1.1',
          controller: widget.fields.address,
          focusNode: _addressFocus,
          autofocus: _desktop && _keyError == null,
          enabled: !_busy,
          error: _addressError,
          validator: _required,
          onChanged: _clearErrors,
          keyboardType: TextInputType.url,
        ),
        SetupField(
          style: style,
          label: 'API key',
          hint: 'Paste it here',
          controller: widget.fields.key,
          focusNode: _keyFocus,
          autofocus: _desktop && _keyError != null,
          enabled: !_busy,
          secret: true,
          error: _keyError,
          validator: _required,
          onChanged: _clearErrors,
          onSubmitted: _submit,
          last: true,
        ),
      ]);

  List<Widget> _camera(SetupStyle style) => _spaced([
        SetupField(
          style: style,
          label: 'Room name',
          hint: 'Workshop',
          controller: widget.fields.name,
          autofocus: _desktop,
          enabled: !_busy,
          capitalization: TextCapitalization.sentences,
        ),
        SetupField(
          style: style,
          label: 'Stream address',
          hint: 'rtsp://192.168.1.50:554/stream',
          controller: widget.fields.stream,
          enabled: !_busy,
          error: _addressError,
          validator: _stream,
          onChanged: _clearErrors,
          keyboardType: TextInputType.url,
        ),
        SetupField(
          style: style,
          label: 'Address away from home (optional)',
          hint: 'rtsp://100.64.0.9:554/stream',
          controller: widget.fields.remote,
          enabled: !_busy,
          validator: (v) => (v?.trim() ?? '').isEmpty ? null : _stream(v),
          onSubmitted: _submit,
          last: true,
          keyboardType: TextInputType.url,
        ),
      ]);
}
