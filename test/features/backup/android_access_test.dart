import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/features/backup/services/google_access.dart';

Matcher _access(AccessTrouble trouble) => throwsA(
    isA<GoogleAccessException>().having((e) => e.trouble, 'trouble', trouble));

void main() {
  test('Android tells the troubles apart', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('tech.voska.rtsp_mixer/google');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? last;
    String? code;
    messenger.setMockMethodCallHandler(channel, (call) async {
      last = call;
      if (code case final code?) throw PlatformException(code: code);
      return 'token';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const access = AndroidGoogleAccess();
    await access.connect();
    expect(last!.arguments, {'scope': driveFolderScope, 'ask': true});
    expect(await access.token(const GoogleGrant(account: 'a@b.c')), 'token');
    expect(last!.arguments,
        {'scope': driveFolderScope, 'ask': false, 'account': 'a@b.c'});
    for (final trouble in AccessTrouble.values) {
      code = trouble.name;
      await expectLater(access.token(const GoogleGrant()), _access(trouble));
    }
    code = 'something else';
    await expectLater(
        access.token(const GoogleGrant()), _access(AccessTrouble.failed));
  });
}
