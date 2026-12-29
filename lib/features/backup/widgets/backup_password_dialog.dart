import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/widgets/look_page.dart';
import '../../transfer/models/settings_bundle.dart';
import '../models/settings_backup.dart';
import '../providers/google_backup_provider.dart';
import '../services/backup_lock.dart';

/// Asks for a new password and puts the cameras behind it. True when it did.
Future<bool> chooseBackupPassword(BuildContext context) async =>
    await showDialog<bool>(
        context: context, builder: (_) => const _ChooseDialog()) ??
    false;

/// What came out of a backup, and with which key. No key: without the cameras.
typedef OpenedBackup = ({SettingsBundle bundle, BackupKey? key});

/// Asks for the password of [backup]. Null when the person gave up.
Future<OpenedBackup?> unlockBackup(
        BuildContext context, SettingsBackup backup) =>
    showDialog<OpenedBackup>(
        context: context, builder: (_) => _UnlockDialog(backup));

class _ChooseDialog extends ConsumerStatefulWidget {
  const _ChooseDialog();

  @override
  ConsumerState<_ChooseDialog> createState() => _ChooseDialogState();
}

class _ChooseDialogState extends ConsumerState<_ChooseDialog> {
  final _first = TextEditingController(), _second = TextEditingController();
  String? _wrongFirst, _wrongSecond;
  bool _busy = false;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  Future<void> _use() async {
    if (_busy) return;
    final password = _first.text;
    setState(() {
      _wrongFirst = password.length < BackupKey.minPassword
          ? 'At least ${BackupKey.minPassword} characters'
          : null;
      _wrongSecond = _wrongFirst == null && password != _second.text
          ? 'Not the same as above'
          : null;
      _busy = _wrongFirst == null && _wrongSecond == null;
    });
    if (!_busy) return;
    try {
      await ref.read(googleBackupProvider.notifier).setPassword(password);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      appLog('BACKUP', 'No key: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _wrongFirst = 'That did not work. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Choose a password'),
        content: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: Spacing.md,
            children: [
              const Text(
                'It locks the addresses of your cameras, the console’s API key '
                'and camera passwords in the backup. You need it to restore '
                'them. Nobody can recover it for you, so write it down.',
              ),
              _PasswordField(
                controller: _first,
                label: 'Password',
                error: _wrongFirst,
                hint: AutofillHints.newPassword,
                enabled: !_busy,
              ),
              _PasswordField(
                controller: _second,
                label: 'Once more',
                error: _wrongSecond,
                hint: AutofillHints.newPassword,
                enabled: !_busy,
                onDone: _use,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _use,
            child: _busy ? const LookSpinner() : const Text('Use it'),
          ),
        ],
      );
}

class _UnlockDialog extends ConsumerStatefulWidget {
  const _UnlockDialog(this.backup);
  final SettingsBackup backup;

  @override
  ConsumerState<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends ConsumerState<_UnlockDialog> {
  final _password = TextEditingController();
  String? _wrong;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() => _busy = true);
    OpenedBackup? opened;
    try {
      final key = await ref.read(backupKeyMakerProvider)(_password.text,
          box: widget.backup.locked);
      final bundle = await widget.backup.unlock(key);
      if (bundle != null) opened = (bundle: bundle, key: key);
    } catch (e) {
      appLog('BACKUP', 'Not unlocked: ${e.runtimeType}');
    }
    if (!mounted) return;
    if (opened != null) return Navigator.of(context).pop(opened);
    setState(() {
      _busy = false;
      _wrong = 'That is not the password of this backup';
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Password of the backup'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: Spacing.md,
          children: [
            const Text(
              'Your cameras are locked with it. Everything else can be '
              'restored without.',
            ),
            _PasswordField(
              controller: _password,
              label: 'Password',
              error: _wrong,
              hint: AutofillHints.password,
              enabled: !_busy,
              onDone: _open,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy
                ? null
                : () => Navigator.of(context)
                    .pop((bundle: widget.backup.settings, key: null)),
            child: const Text('Without the cameras'),
          ),
          FilledButton(
            onPressed: _busy ? null : _open,
            child: _busy ? const LookSpinner() : const Text('Unlock'),
          ),
        ],
      );
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.enabled,
    this.error,
    this.onDone,
  });

  final TextEditingController controller;
  final String label, hint;
  final String? error;
  final bool enabled;
  final VoidCallback? onDone;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        enabled: widget.enabled,
        obscureText: _hidden,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: [widget.hint],
        textInputAction:
            widget.onDone == null ? TextInputAction.next : TextInputAction.done,
        onSubmitted: widget.onDone == null ? null : (_) => widget.onDone!(),
        decoration: InputDecoration(
          labelText: widget.label,
          errorText: widget.error,
          errorMaxLines: 3,
          suffixIcon: IconButton(
            icon: Icon(_hidden
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined),
            tooltip: _hidden ? 'Show the password' : 'Hide the password',
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );
}
