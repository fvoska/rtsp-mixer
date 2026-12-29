/// Which of the two looks the app wears. Both show the same things and offer
/// the same controls; only the drawing differs.
enum AppLook {
  /// "Playful": the toy mixing desk. Moves.
  toy,

  /// "Plain": charts and faders. Nothing moves by itself.
  plain,
}

const _appLookNames = <AppLook, String>{
  AppLook.toy: 'toy',
  AppLook.plain: 'plain',
};

String appLookToName(AppLook look) => _appLookNames[look] ?? 'toy';

/// Tolerant: a missing or unknown value (an older or newer settings blob)
/// reads as [AppLook.toy].
AppLook appLookFromName(Object? raw) {
  for (final entry in _appLookNames.entries) {
    if (entry.value == raw) return entry.key;
  }
  return AppLook.toy;
}

/// The name shown to people.
String appLookLabel(AppLook look) => switch (look) {
      AppLook.toy => 'Playful',
      AppLook.plain => 'Plain',
    };
