import 'package:flutter/foundation.dart';

/// Only Android can change the launcher icon, and only there do media keys
/// and audio devices reach the app.
bool get onAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
