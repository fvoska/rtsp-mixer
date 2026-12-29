import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;

import '../../../core/logging/app_logger.dart';
import '../helpers/peer_urls.dart';
import '../models/battery_status.dart';

/// Polls a paired phone's `/status` endpoint for its microphone level and
/// battery.
///
/// The monitor's loudness proxy is the encoded audio bitrate, which is
/// constant for a PCM stream — so a phone camera reports its own RMS level
/// and this poller keeps the latest value per camera. The audio poll loop
/// reads [levelFor] synchronously; a stale or failed poll degrades to null
/// (caller keeps the previous level) and never to an exception.
class PeerLevelPoller {
  PeerLevelPoller({
    this.interval = const Duration(milliseconds: 500),
    this.timeout = const Duration(milliseconds: 900),
    this.staleAfter = const Duration(seconds: 3),
    this.onTold,
    Future<Map<String, dynamic>?> Function(String url, Duration timeout)? fetch,
  }) {
    _fetch = fetch ?? _fetchOverOne;
  }

  final Duration interval;
  final Duration timeout;
  final Duration staleAfter;
  late final Future<Map<String, dynamic>?> Function(
      String url, Duration timeout) _fetch;

  /// Kept between polls: a connection of its own for each would be more
  /// traffic than the answers.
  HttpClient? _client;

  Future<Map<String, dynamic>?> _fetchOverOne(
      String url, Duration timeout) async {
    final client = _client ??= HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 10);
    try {
      return await _get(client, url, timeout);
    } catch (_) {
      // It may hang on an address the phone has left.
      if (identical(_client, client)) _client = null;
      client.close(force: true);
      rethrow;
    }
  }

  /// What a phone says about its network, whenever that changes: where it can
  /// be reached, and whether it is on mobile data.
  final void Function(String cameraId, List<String> addresses, bool mobile)?
      onTold;

  /// On mobile data: half as often, and with more patience.
  static const _slowInterval = Duration(seconds: 1);
  static const _slowTimeout = Duration(seconds: 2);
  static const _slowStaleAfter = Duration(seconds: 6);

  final Map<String, _Entry> _entries = {};

  /// Start (or re-target) polling for [cameraId].
  void start(String cameraId, String? statusUrl, {bool slow = false}) {
    if (statusUrl == null || statusUrl.isEmpty) return;
    final existing = _entries[cameraId];
    if (existing != null && existing.url == statusUrl && existing.slow == slow) {
      return;
    }
    existing?.timer.cancel();
    final entry = _Entry(statusUrl, slow: slow);
    entry.timer = Timer.periodic(slow ? _slowInterval : interval, (_) => _tick(cameraId, entry));
    _entries[cameraId] = entry;
    // ignore: unawaited_futures
    _tick(cameraId, entry);
  }

  void stop(String cameraId) {
    _entries.remove(cameraId)?.timer.cancel();
    if (_entries.isEmpty) _closeClient();
  }

  void stopAll() {
    for (final e in _entries.values) {
      e.timer.cancel();
    }
    _entries.clear();
    _closeClient();
  }

  void _closeClient() {
    _client?.close(force: true);
    _client = null;
  }

  bool _isStale(_Entry e) =>
      DateTime.now().difference(e.lastOk!) >
      (e.slow ? _slowStaleAfter : staleAfter);

  /// Latest level in 0..1, or null when unknown/stale.
  double? levelFor(String cameraId) {
    final e = _entries[cameraId];
    if (e == null || e.lastOk == null) return null;
    if (_isStale(e)) return null;
    return e.level;
  }

  /// Latest host-measured dBFS, or null when unknown/stale (hosts from an
  /// older build report only the 0..1 level).
  double? dbFor(String cameraId) {
    final e = _entries[cameraId];
    if (e == null || e.lastOk == null || e.levelDb == null) return null;
    if (_isStale(e)) return null;
    return e.levelDb;
  }

  /// Whether the phone said that it is on mobile data.
  bool isOnMobileData(String cameraId) => _entries[cameraId]?.mobile ?? false;

  /// Latest listener count reported by the host, if known.
  int? listenersFor(String cameraId) => _entries[cameraId]?.listeners;

  /// The host phone's battery, or null when it did not report one (older
  /// build, no battery) or the last poll is stale — a reading from a phone
  /// that stopped answering would be misleading.
  BatteryStatus? batteryFor(String cameraId) {
    final e = _entries[cameraId];
    if (e == null || e.lastOk == null || e.battery == null) return null;
    if (_isStale(e)) return null;
    return e.battery;
  }

  Future<void> _tick(String cameraId, _Entry entry) async {
    if (entry.inFlight) return;
    entry.inFlight = true;
    try {
      final json = await _fetch(entry.url, entry.slow ? _slowTimeout : timeout);
      // Stopped or re-targeted while the answer was on its way.
      if (!identical(_entries[cameraId], entry)) return;
      if (json == null) return;
      final level = json['level'];
      if (level is num && level.isFinite) {
        entry.level = level.toDouble().clamp(0.0, 1.0);
        entry.lastOk = DateTime.now();
      }
      final db = json['levelDb'];
      entry.levelDb = db is num && db.isFinite ? db.toDouble() : null;
      final listeners = json['listeners'];
      if (listeners is int) entry.listeners = listeners;
      entry.battery = BatteryStatus.tryFromJson(json['battery']);
      final addresses = knownAddresses(json['addresses']);
      final mobile = json['mobile'] == true;
      if (!listEquals(addresses, entry.addresses) || mobile != entry.mobile) {
        entry.addresses = addresses;
        entry.mobile = mobile;
        onTold?.call(cameraId, addresses, mobile);
      }
    } catch (e) {
      // Logged sparsely: this runs twice a second per phone camera.
      if (entry.failures++ % 20 == 0) {
        appLog('PEER_LEVEL', '$cameraId status poll failed: $e');
      }
    } finally {
      entry.inFlight = false;
    }
  }

  /// What the phone at [url] says about itself right now. Throws when it does
  /// not answer.
  static Future<Map<String, dynamic>?> fetchStatus(
      String url, Duration timeout) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      return await _get(client, url, timeout);
    } finally {
      client.close(force: true);
    }
  }

  static Future<Map<String, dynamic>?> _get(
      HttpClient client, String url, Duration timeout) async {
    final req = await client.getUrl(Uri.parse(url)).timeout(timeout);
    final res = await req.close().timeout(timeout);
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    final body = await utf8.decoder.bind(res).join().timeout(timeout);
    final decoded = jsonDecode(body);
    return decoded is Map<String, dynamic> ? decoded : null;
  }
}

class _Entry {
  _Entry(this.url, {this.slow = false});
  final String url;
  final bool slow;
  List<String> addresses = const [];
  bool mobile = false;
  late Timer timer;
  double level = 0.0;
  double? levelDb;
  int? listeners;
  BatteryStatus? battery;
  DateTime? lastOk;
  bool inFlight = false;
  int failures = 0;
}
