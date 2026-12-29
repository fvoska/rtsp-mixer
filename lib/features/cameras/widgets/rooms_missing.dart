import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/look/app_look.dart';
import '../../../core/models/app_error.dart';
import '../../../core/theme/toy_theme.dart';
import 'picker_button.dart';

/// Waiting for the console. It may never answer, so after a while there is a
/// way out of the wait.
class RoomsLoading extends StatefulWidget {
  const RoomsLoading({super.key, required this.look, required this.onRetry});

  final AppLook look;
  final VoidCallback onRetry;

  static const patience = Duration(seconds: 8);

  @override
  State<RoomsLoading> createState() => _RoomsLoadingState();
}

class _RoomsLoadingState extends State<RoomsLoading> {
  Timer? _timer;
  bool _late = false;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  void _wait() {
    _timer?.cancel();
    _timer = Timer(RoomsLoading.patience, () {
      if (mounted) setState(() => _late = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _retry() {
    setState(() => _late = false);
    _wait();
    widget.onRetry();
  }

  @override
  Widget build(BuildContext context) => _Message(
        look: widget.look,
        leading: const CircularProgressIndicator(),
        title: 'Looking for your cameras',
        line: _late
            ? 'This is taking long. Is this phone on the same network as your '
                'console?'
            : null,
        onRetry: _late ? _retry : null,
      );
}

/// The list could not be read at all.
class RoomsFailed extends StatelessWidget {
  const RoomsFailed({
    super.key,
    required this.look,
    required this.error,
    required this.onRetry,
  });

  final AppLook look;
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    return _Message(
      look: look,
      leading: Icon(Icons.error_outline,
          size: 48, color: Theme.of(context).colorScheme.error),
      title: 'Your rooms did not load',
      line: error is AppError
          ? error.message
          : 'Something went wrong on this phone. Logs has the details.',
      onRetry: onRetry,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.look,
    required this.leading,
    required this.title,
    required this.line,
    required this.onRetry,
  });

  final AppLook look;
  final Widget leading;
  final String title;
  final String? line;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toy = look == AppLook.toy;
    final line = this.line, onRetry = this.onRetry;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Padding(
                  padding: const EdgeInsets.only(bottom: 12), child: leading),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: toy ? context.toy.ink : null),
              ),
              if (line != null)
                Text(
                  line,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                      color: toy
                          ? context.toy.ink
                          : theme.colorScheme.onSurfaceVariant),
                ),
              if (onRetry != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: PickerButton(
                    look: look,
                    label: 'Try again',
                    onPressed: onRetry,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
