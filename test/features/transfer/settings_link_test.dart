import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rtsp_mixer/core/providers/settings_provider.dart';
import 'package:rtsp_mixer/features/monitoring/models/video_view.dart';
import 'package:rtsp_mixer/features/transfer/models/settings_bundle.dart';
import 'package:rtsp_mixer/features/transfer/services/settings_link.dart';

import '../../support/logging.dart';

SettingsBundle _bundle({int views = 1}) => SettingsBundle(
      settings: const AppSettings(cameraOrder: ['b', 'a']),
      // Stands in for pictures: a lot that does not get smaller.
      views: {
        for (var i = 0; i < views; i++)
          '$i-${base64Url.encode([for (var k = 0; k < 60; k++) Random(i * 99 + k).nextInt(256)])}':
              const VideoView(scale: 2, centerX: 0.4, centerY: 0.6),
      },
      access: const CameraAccess(host: '192.168.1.1', apiKey: 'top-secret-key'),
    );

void main() {
  installAppLoggerTestIsolation();

  SettingsLink link([List<String> at = const ['127.0.0.1']]) => SettingsLink(
      addresses: () async => at, patience: const Duration(seconds: 2));

  Matcher trouble(LinkTrouble t) => throwsA(isA<SettingsLinkException>()
      .having((e) => e.trouble, 'trouble', t));

  test('one small code brings the whole file, as it is', () async {
    for (final views in [1, 6000]) {
      final sent = _bundle(views: views);
      final offer = await link().offer(sent);
      expect(offer.code.length, lessThan(200), reason: 'easy to scan');
      final got = await link().fetch(SettingsTicket.tryParse(offer.code)!);
      expect(got.toFile(), sent.toFile());
      if (views > 1) expect(sent.toFile().length, greaterThan(800 * 1024));
      await offer.delivered.timeout(const Duration(seconds: 2));
      await offer.close();
    }
  });

  test('tries every address of the other phone', () async {
    final offer = await link(['192.0.2.1', '127.0.0.1']).offer(_bundle());
    final ticket = SettingsTicket.tryParse(offer.code)!;
    expect(ticket.addresses, ['192.0.2.1', '127.0.0.1']);
    expect((await link().fetch(ticket)).access!.apiKey, 'top-secret-key');
    await offer.close();
  });

  test('the WiFi sees nothing that is in it', () async {
    final offer = await link().offer(_bundle());
    final ticket = SettingsTicket.tryParse(offer.code)!;
    final client = HttpClient();
    Future<(int, String)> get(String id) async {
      final response = await (await client.getUrl(Uri.parse(
              'http://127.0.0.1:${ticket.port}/roomtone/v1/settings/$id')))
          .close();
      final bytes = [for (final part in await response.toList()) ...part];
      return (response.statusCode, latin1.decode(bytes));
    }

    final (status, body) = await get(ticket.id);
    expect(status, 200);
    for (final word in ['secret', '192.168', 'roomtone', 'settings']) {
      expect(body, isNot(contains(word)));
    }
    expect(await get('guessed-id-0'), (404, ''));
    expect(await get(''), (404, ''));
    client.close();
    await offer.close();
  });

  test('two offers share no key', () async {
    final one = await link().offer(_bundle()), two = await link().offer(_bundle());
    final a = SettingsTicket.tryParse(one.code)!;
    final b = SettingsTicket.tryParse(two.code)!;
    expect(a.key, isNot(b.key));
    expect(a.id, isNot(b.id));
    // With the key of another one it stays shut.
    final wrong = SettingsTicket(
        addresses: a.addresses, port: a.port, id: a.id, key: b.key);
    await expectLater(link().fetch(wrong), trouble(LinkTrouble.unreadable));
    await one.close();
    await two.close();
  });

  test('says why nothing came', () async {
    await expectLater(
        link(const []).offer(_bundle()), trouble(LinkTrouble.noNetwork));
    final offer = await link().offer(_bundle());
    final ticket = SettingsTicket.tryParse(offer.code)!;
    await offer.close();
    await expectLater(link().fetch(ticket), trouble(LinkTrouble.unreachable));
  });

  test('endless, silent and foreign servers do no harm', () async {
    Future<void> against(
        Future<void> Function(HttpRequest) answer, LinkTrouble says) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) => answer(r).catchError((_) {}));
      final offer = await link().offer(_bundle());
      final real = SettingsTicket.tryParse(offer.code)!;
      await offer.close();
      final ticket = SettingsTicket(
          addresses: const ['127.0.0.1'],
          port: server.port,
          id: real.id,
          key: real.key);
      await expectLater(
          const SettingsLink(patience: Duration(milliseconds: 700))
              .fetch(ticket),
          trouble(says));
      await server.close(force: true);
    }

    await against((r) async {
      final block = List.filled(1 << 20, 7);
      for (var i = 0; i < 64; i++) {
        r.response.add(block);
        await r.response.flush();
      }
      await r.response.close();
    }, LinkTrouble.unreadable);
    await against((r) async {}, LinkTrouble.unreachable);
    await against((r) async {
      r.response.write('hello');
      await r.response.close();
    }, LinkTrouble.unreadable);
    await against((r) async {
      await r.response.redirect(Uri.parse('http://127.0.0.1:1/'));
    }, LinkTrouble.unreachable);
  });

  test('anything else a camera sees is no ticket', () async {
    final offer = await link().offer(_bundle());
    final good = offer.code;
    await offer.close();
    expect(SettingsTicket.tryParse(' $good '), isNotNull);
    for (final raw in [
      '', 'WIFI:S:home;;', 'https://example.com', 'roomtone://settings',
      'roomtone://pair?v=1&id=x&h=1.2.3.4&p=1&c=2', 'roomtone://settings?%',
      good.replaceFirst('v=1', 'v=2'),
      good.replaceFirst('127.0.0.1', 'evil.example.com'),
      good.replaceFirst('127.0.0.1', '1.2.3.4%2Fx'),
      good.replaceFirst(RegExp(r'p=\d+'), 'p=99999'),
      good.replaceFirst(RegExp(r't=[^&]+'), 't=..%2F..%2Fetc'),
      good.substring(0, good.length - 6), '$good${'x' * 600}', //
    ]) {
      expect(SettingsTicket.tryParse(raw), isNull, reason: raw);
    }
  });
}
