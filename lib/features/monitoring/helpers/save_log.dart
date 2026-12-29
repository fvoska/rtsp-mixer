import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';

/// Lets the person choose where [text] goes. Null when they chose nowhere.
typedef TextSaver = Future<Object?> Function(String name, String text);

final textSaverProvider = Provider<TextSaver>((ref) => (name, text) =>
    FilePicker.saveFile(
      dialogTitle: 'Save log',
      fileName: name,
      bytes: utf8.encode(text),
      mimeType: 'text/plain',
    ));

/// Saves a log and says how it went.
Future<void> saveLog(
    BuildContext context, WidgetRef ref, String name, String text) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String words) =>
      messenger.showSnackBar(SnackBar(content: Text(words)));
  try {
    if (await ref.read(textSaverProvider)(name, text) != null) {
      say('Log saved');
    }
  } catch (e) {
    appLog('UI', 'Could not save the log: $e');
    say('Could not save the log. Copy it instead.');
  }
}

Future<void> copyLog(BuildContext context, String text) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await Clipboard.setData(ClipboardData(text: text));
    messenger
        .showSnackBar(const SnackBar(content: Text('Log copied to clipboard')));
  } catch (e) {
    // A clipboard has a limit of its own.
    appLog('UI', 'Could not copy the log: $e');
    messenger.showSnackBar(const SnackBar(
        content: Text('The log is too long to copy. Save it to a file.')));
  }
}
