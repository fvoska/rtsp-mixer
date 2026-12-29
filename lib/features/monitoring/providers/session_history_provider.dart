import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../models/health_event.dart';
import '../models/session.dart';
import '../services/session_history_repository.dart';
import '../services/session_log.dart';

/// Immutable snapshot of session history.
///
/// `current` is the in-flight session (or null if no session is running).
/// `past` is the list of finalized sessions, most-recent first, max length 100.
class SessionHistory {
  final Session? current;
  final List<Session> past;

  const SessionHistory({this.current, this.past = const []});

  SessionHistory copyWith({
    Object? current = _sentinel,
    List<Session>? past,
  }) =>
      SessionHistory(
        current: current == _sentinel ? this.current : current as Session?,
        past: past ?? this.past,
      );

  static const Object _sentinel = Object();
}

/// Injectable repository — overridden in tests.
final sessionHistoryRepositoryProvider =
    Provider<SessionHistoryRepository>((_) => SessionHistoryRepository());

/// Provider for the persistent session history.
///
/// Responsibilities:
/// - load from disk on first build
/// - expose [beginSession] / [recordEvent] / [endCurrentSession]
/// - debounce disk writes by 1s
/// - flush on `AppLifecycleState.paused` / `detached`
/// - flush on dispose
///
/// All disk operations are wrapped — failures log via `appLog('SESSION', ...)`
/// and degrade silently. The audio pipeline must never see an exception bubble
/// up from this provider (CLAUDE.md "no exception may kill a running audio stream").
class SessionHistoryNotifier extends AsyncNotifier<SessionHistory> {
  Timer? _debounce;
  _LifecycleListener? _lifecycleListener;

  /// Snapshot kept in sync with [state] so we can flush from `onDispose`,
  /// where Riverpod 3 forbids reading `state` or other providers.
  SessionHistory? _latest;

  /// Captured at build() time so onDispose doesn't need to call ref.read.
  SessionHistoryRepository? _repo;
  SessionLog? _log;

  static const _debounceDuration = Duration(seconds: 1);

  @override
  Future<SessionHistory> build() async {
    final repo = ref.read(sessionHistoryRepositoryProvider);
    _repo = repo;
    _log = ref.read(sessionLogProvider);
    final loaded = await repo.load();
    appLog('SESSION',
        'build: loaded current=${loaded.current?.id ?? 'null'} past=${loaded.past.length}');

    // Register a lifecycle observer so we flush before the OS kills us.
    final listener = _LifecycleListener((s) {
      appLog('LIFECYCLE', 'App is ${s.name}');
      if (s == AppLifecycleState.paused || s == AppLifecycleState.detached) {
        appLog('SESSION', 'lifecycle=$s — flushing');
        // Fire and forget; flush itself never throws.
        flush();
        _log?.flush();
      }
    });
    _lifecycleListener = listener;
    try {
      WidgetsBinding.instance.addObserver(listener);
    } catch (e) {
      appLog('SESSION', 'addObserver failed (test env?): $e');
    }

    ref.onDispose(() {
      _debounce?.cancel();
      try {
        if (_lifecycleListener != null) {
          WidgetsBinding.instance.removeObserver(_lifecycleListener!);
        }
      } catch (e) {
        appLog('SESSION', 'removeObserver failed: $e');
      }
      // Best-effort flush on dispose. Uses captured _latest + _repo because
      // Riverpod 3 disallows touching state or ref.read inside onDispose.
      _log?.flush();
      final s = _latest;
      final r = _repo;
      if (s != null && r != null) {
        // Fire and forget — provider is being torn down.
        r.save(current: s.current, past: s.past);
      }
    });

    final initial = SessionHistory(current: loaded.current, past: loaded.past);
    _latest = initial;
    return initial;
  }

  /// Update both [state] and the [_latest] snapshot in one place so they
  /// don't drift.
  void _setState(SessionHistory next) {
    _latest = next;
    state = AsyncData(next);
  }

  /// Begin a new session for [cameras]. If a session is already in flight,
  /// this is a no-op with a warning log (defense in depth — the canonical
  /// idempotency guard lives in `audio_player_provider.startMonitoring`).
  Future<void> beginSession(List<({String id, String name})> cameras) async {
    try {
      final cur = _latest;
      if (cur?.current != null) {
        appLog('SESSION',
            'beginSession called while session ${cur!.current!.id} is in flight — noop');
        // The app was ended and goes on with it.
        _log?.begin(cur.current!.id);
        return;
      }
      final session = Session.start(cameras: cameras);
      _log?.begin(session.id);
      appLog('SESSION',
          'beginSession id=${session.id} cameras=${cameras.length}');
      _setState(SessionHistory(
        current: session,
        past: cur?.past ?? const [],
      ));
      _scheduleFlush();
    } catch (e, st) {
      appLog('SESSION', 'beginSession failed: $e; stack=$st');
    }
  }

  /// Note that [camera] joined the current session, so the summary lists it and
  /// it counts as used. No-op if no session is running.
  void addCamera(({String id, String name}) camera) {
    try {
      final cur = _latest;
      final session = cur?.current;
      if (session == null) return;
      final updated = session.withCameraAdded(camera);
      if (identical(updated, session)) return;
      _setState(cur!.copyWith(current: updated));
      _scheduleFlush();
    } catch (e, st) {
      appLog('SESSION', 'addCamera failed: $e; stack=$st');
    }
  }

  /// Append [e] to the current session. No-op if no session is running.
  void recordEvent(HealthEvent e) {
    try {
      final cur = _latest;
      final session = cur?.current;
      if (session == null) {
        // Pre-session events (e.g., from a notifier wired before startMonitoring)
        // are dropped by design — they have no session to belong to.
        return;
      }
      appLog(
          'EVENT',
          [e.type.name, ?e.cameraName, ?e.detail].join(', '));
      _setState(cur!.copyWith(
        current: session.withEventAppended(e),
      ));
      _scheduleFlush();
    } catch (err, st) {
      appLog('SESSION', 'recordEvent failed: $err; stack=$st');
    }
  }

  /// Move the current session into `past` (trimmed to [SessionHistoryRepository.maxPast])
  /// and clear `current`.
  /// Awaits a synchronous flush so the freshly-ended session is on disk before
  /// the caller proceeds (Stop button + restart-and-see-history flow).
  Future<void> endCurrentSession() async {
    try {
      final cur = _latest;
      final session = cur?.current;
      if (session == null) {
        appLog('SESSION', 'endCurrentSession: no current session — noop');
        return;
      }
      final ended = session.ended();
      final newPast = [ended, ...(cur!.past)];
      final trimmed = newPast.length > SessionHistoryRepository.maxPast
          ? newPast.sublist(0, SessionHistoryRepository.maxPast)
          : newPast;
      appLog('SESSION',
          'endCurrentSession id=${ended.id} events=${ended.events.length}');
      _setState(SessionHistory(
        current: null,
        past: trimmed,
      ));
      // Cancel any pending debounce and write through immediately.
      _debounce?.cancel();
      _debounce = null;
      await flush();
      await _log?.end();
    } catch (e, st) {
      appLog('SESSION', 'endCurrentSession failed: $e; stack=$st');
    }
  }

  /// Adds finished sessions from a backup. What is here already stays as it is.
  Future<void> adoptPast(List<Session> sessions) async {
    try {
      await future;
      final cur = _latest ?? const SessionHistory();
      final known = {cur.current?.id, for (final s in cur.past) s.id};
      final added = [
        for (final s in sessions)
          if (s.endedAt != null && known.add(s.id)) s,
      ];
      if (added.isEmpty) return;
      final past = [...cur.past, ...added]
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
      appLog('SESSION', 'adoptPast: ${added.length} from a backup');
      _setState(cur.copyWith(
          past: past.take(SessionHistoryRepository.maxPast).toList()));
      await flush();
    } catch (e, st) {
      appLog('SESSION', 'adoptPast failed: $e; stack=$st');
    }
  }

  /// Cancel any pending debounce and write the current state to disk.
  /// Never throws — repository swallows IO errors and logs them.
  Future<void> flush() async {
    _debounce?.cancel();
    _debounce = null;
    final s = _latest;
    final r = _repo;
    if (s == null || r == null) return;
    try {
      await r.save(current: s.current, past: s.past);
    } catch (e, st) {
      appLog('SESSION', 'flush: unexpected error ($e); stack=$st');
    }
  }

  void _scheduleFlush() {
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, () {
      flush();
    });
  }
}

/// Internal helper: AsyncNotifier can't be a WidgetsBindingObserver directly
/// (per the plan's critical constraint #5 — mixin needs a class).
class _LifecycleListener with WidgetsBindingObserver {
  _LifecycleListener(this._onLifecycle);
  final void Function(AppLifecycleState) _onLifecycle;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _onLifecycle(state);
  }
}

final sessionHistoryProvider =
    AsyncNotifierProvider<SessionHistoryNotifier, SessionHistory>(
  SessionHistoryNotifier.new,
);
