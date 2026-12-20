import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/desktop_control/control_protocol.dart';

class FakeTarget implements ControlTarget {
  FakeTarget(this.cams, {this.monitoring = true});
  final List<ControlCamera> cams;
  @override
  bool monitoring;
  final volumes = <String, double>{};
  final mutes = <String>[];
  bool throwOnSet = false;

  @override
  List<ControlCamera> cameras() => cams;

  @override
  bool setVolume(String id, double volume) {
    if (throwOnSet) throw StateError('boom');
    if (!cams.any((c) => c.id == id)) return false;
    volumes[id] = volume;
    return true;
  }

  @override
  bool toggleMute(String id) {
    if (!cams.any((c) => c.id == id)) return false;
    mutes.add(id);
    return true;
  }
}

Map<String, dynamic> call(ControlTarget t, String line) =>
    jsonDecode(handleControlRequest(line, t)) as Map<String, dynamic>;

void main() {
  final target = FakeTarget(const [
    ControlCamera(
      id: 'fiona',
      name: 'Fiona',
      status: 'live',
      volume: 72,
      muted: false,
      level: 0.41234,
    ),
    ControlCamera(
      id: 'porch',
      name: 'Porch',
      status: 'reconnecting',
      volume: 40,
      muted: true,
      level: 0,
    ),
  ]);

  test('status lists every camera', () {
    final r = call(target, '{"op":"status"}');
    expect(r['ok'], isTrue);
    expect(r['monitoring'], isTrue);
    final cams = r['cameras'] as List;
    expect(cams, hasLength(2));
    expect(cams.first, {
      'id': 'fiona',
      'name': 'Fiona',
      'status': 'live',
      'volume': 72,
      'muted': false,
      'level': 0.412,
    });
    expect(cams.last['status'], 'reconnecting');
    expect(cams.last['muted'], isTrue);
  });

  test('setVolume clamps and forwards', () {
    expect(
      call(target, '{"op":"setVolume","id":"fiona","volume":55}')['ok'],
      isTrue,
    );
    expect(target.volumes['fiona'], 55);
    call(target, '{"op":"setVolume","id":"fiona","volume":250}');
    expect(target.volumes['fiona'], 100);
    call(target, '{"op":"setVolume","id":"fiona","volume":-3}');
    expect(target.volumes['fiona'], 0);
  });

  test('toggleMute forwards', () {
    expect(call(target, '{"op":"toggleMute","id":"porch"}')['ok'], isTrue);
    expect(target.mutes, ['porch']);
  });

  test('unknown camera is an error, not a throw', () {
    final r = call(target, '{"op":"toggleMute","id":"nope"}');
    expect(r['ok'], isFalse);
    expect(r['error'], 'unknown camera');
  });

  for (final bad in [
    'not json',
    '[]',
    '{}',
    '{"op":"reboot"}',
    '{"op":"setVolume","id":"fiona"}',
    '{"op":"setVolume","id":7,"volume":5}',
    '{"op":"setVolume","id":"fiona","volume":"loud"}',
    '{"op":"toggleMute"}',
  ]) {
    test('rejects $bad', () {
      expect(call(target, bad)['ok'], isFalse);
    });
  }

  test('a failing target becomes an error reply', () {
    final t = FakeTarget(target.cams)..throwOnSet = true;
    final r = call(t, '{"op":"setVolume","id":"fiona","volume":5}');
    expect(r['ok'], isFalse);
  });

  test('not monitoring reports no cameras', () {
    final r = call(FakeTarget(const [], monitoring: false), '{"op":"status"}');
    expect(r['monitoring'], isFalse);
    expect(r['cameras'], isEmpty);
  });
}
