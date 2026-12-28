import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Opens the setup over the app. Nothing is signed out, and going back leaves
/// the look, the chosen rooms and a running session as they were.
Future<void> showSetupAgain(BuildContext context) =>
    context.push<void>('/welcome?again=1');
