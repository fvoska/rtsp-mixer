/// How the camera selection screen orders its list.
enum CameraSort {
  /// The user's own order, set by dragging. Until they drag something this is
  /// the built-in order: Unifi, then manual cameras, then paired phones.
  custom,
  alphabetical,
  recentlyUsed,

  /// By number of sessions in the last `AppSettings.cameraSortDays` days.
  mostUsed,
}

/// Default window for [CameraSort.mostUsed], and the choices offered.
const kDefaultCameraSortDays = 7;
const kCameraSortDayChoices = [3, 7, 14, 30, 90];
const kMaxCameraSortDays = 365;

const _names = <CameraSort, String>{
  CameraSort.custom: 'custom',
  CameraSort.alphabetical: 'alphabetical',
  CameraSort.recentlyUsed: 'recentlyUsed',
  CameraSort.mostUsed: 'mostUsed',
};

/// Persisted by name, never by index, so reordering the enum is harmless.
String cameraSortToName(CameraSort sort) => _names[sort] ?? 'custom';

/// Tolerant: absent, unknown or wrong-typed reads as [CameraSort.custom].
CameraSort cameraSortFromName(Object? raw) {
  for (final entry in _names.entries) {
    if (entry.value == raw) return entry.key;
  }
  return CameraSort.custom;
}

/// The chosen order in words, for the picker's header.
String cameraSortLabel(CameraSort sort, int days) => switch (sort) {
      CameraSort.custom => 'Your order',
      CameraSort.alphabetical => 'A to Z',
      CameraSort.recentlyUsed => 'Recently used',
      CameraSort.mostUsed => 'Most used, last $days days',
    };
