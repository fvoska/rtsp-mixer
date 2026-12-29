/// How sharp the picture of one room is in "Auto".
///
/// No network tells what it has to spare, so this finds out: it begins with
/// the best, gives way at the first sign of trouble and tries one step better
/// after a calm while. Every time that goes wrong it waits twice as long.
///
/// Only for the picture. The sound has a stream of its own, which no change of
/// quality ever touches.
class AutoQuality {
  /// [careful] begins with the smallest: on the way in from outside there is
  /// less to spare than at home.
  AutoQuality(this.ladder, {required DateTime now, bool careful = false})
      : assert(ladder.isNotEmpty),
        _at = careful ? ladder.length - 1 : 0,
        _calmSince = now,
        _heldSince = now;

  /// Best first, never empty.
  final List<String> ladder;

  /// A step up counts as good after this long, and the first one is tried
  /// after this long.
  static const calm = Duration(minutes: 1);
  static const longestWait = Duration(minutes: 16);

  /// A single hiccup happens on any WiFi. Two of them this close do not.
  static const _together = Duration(minutes: 1);

  /// One hiccup can be seen more than once.
  static const _same = Duration(seconds: 3);

  int _at;
  Duration _wait = calm;
  DateTime _calmSince, _heldSince;
  DateTime? _lateAt;

  /// The last step up has yet to prove itself.
  bool _trying = false;

  /// The quality to show at [now].
  String pick(DateTime now) {
    if (_trying && now.difference(_heldSince) >= calm) {
      _trying = false;
      _wait = calm;
    }
    if (_at > 0 && now.difference(_calmSince) >= _wait) {
      _at--;
      _trying = true;
      _calmSince = _heldSince = now;
    }
    return ladder[_at];
  }

  /// The picture is switched on again. While it was off nothing was proven.
  void resume(DateTime now) {
    _heldSince = now;
    _lateAt = null;
  }

  /// The picture had fallen behind.
  void late(DateTime now) {
    final last = _lateAt;
    if (last != null && now.difference(last) < _same) return;
    if (last != null && now.difference(last) < _together) {
      _giveWay(now, _at + 1);
    } else {
      _lateAt = _calmSince = now;
    }
  }

  /// The picture stands still.
  void still(DateTime now) => _giveWay(now, _at + 1);

  /// Sound was lost. It comes first, so the picture takes as little as it can.
  void soundLost(DateTime now) => _giveWay(now, ladder.length - 1);

  void _giveWay(DateTime now, int to) {
    if (_trying) {
      _trying = false;
      final longer = _wait * 2;
      _wait = longer > longestWait ? longestWait : longer;
    }
    _at = to.clamp(0, ladder.length - 1);
    _calmSince = now;
    _lateAt = null;
  }
}
