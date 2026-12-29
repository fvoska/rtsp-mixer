import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/look/app_look.dart';
import 'package:rtsp_mixer/core/look/look_launcher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test/look');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  LookLauncher launcher() => LookLauncher(channel: channel, isAndroid: true);

  test('tells the activity the look, the setting and whether it is busy',
      () async {
    await launcher().update(look: AppLook.plain, match: true, busy: false);

    expect(calls.single.method, 'update');
    expect(
      calls.single.arguments,
      {'look': 'plain', 'match': true, 'busy': false},
    );
  });

  test('sends again only when something changed', () async {
    final l = launcher();
    await l.update(look: AppLook.toy, match: true, busy: false);
    await l.update(look: AppLook.toy, match: true, busy: false);
    expect(calls, hasLength(1));

    await l.update(look: AppLook.plain, match: true, busy: false);
    await l.update(look: AppLook.plain, match: false, busy: false);
    await l.update(look: AppLook.plain, match: false, busy: true);
    expect(calls, hasLength(4));
  });

  test('a failure does not throw, and the same wish is sent again', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      throw PlatformException(code: 'look');
    });
    final l = launcher();
    await l.update(look: AppLook.plain, match: true, busy: false);
    await l.update(look: AppLook.plain, match: true, busy: false);
    expect(calls, hasLength(2));
  });

  test('a missing native side does not throw', () async {
    messenger.setMockMethodCallHandler(channel, null);
    await launcher().update(look: AppLook.toy, match: true, busy: true);
  });

  test('a late failure does not forget a newer wish', () async {
    final first = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (calls.length == 1) await first.future;
      return null;
    });
    final l = launcher();
    final slow = l.update(look: AppLook.plain, match: true, busy: false);
    await l.update(look: AppLook.plain, match: true, busy: true);
    first.completeError(PlatformException(code: 'look'));
    await slow;
    await l.update(look: AppLook.plain, match: true, busy: true);
    expect(calls, hasLength(2));
  });

  test('does nothing away from Android', () async {
    final l = LookLauncher(channel: channel, isAndroid: false);
    await l.update(look: AppLook.plain, match: true, busy: false);
    expect(calls, isEmpty);
  });
}
