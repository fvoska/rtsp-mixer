import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../peer/peer_protocol.dart';
import '../../peer/services/discovery.dart';
import '../models/settings_bundle.dart';

/// What the one QR code says: where the settings are, and the key that opens
/// them. The key is nowhere but in the code, so the WiFi may listen.
@immutable
class SettingsTicket {
  const SettingsTicket({
    required this.addresses,
    required this.port,
    required this.id,
    required this.key,
  });

  static const _version = '1', _most = 6;
  static const keyBytes = 32;

  /// IPv4 addresses of the phone that gives, most likely ones first.
  final List<String> addresses;
  final int port;
  final String id;
  final Uint8List key;

  /// Secret. Never log it.
  String get code => Uri(
        scheme: 'roomtone',
        host: 'settings',
        queryParameters: {
          'v': _version,
          'a': addresses.take(_most).join(','),
          'p': '$port',
          't': id,
          'k': _text(key),
        },
      ).toString();

  /// Whether [raw] is meant for this, readable or not.
  static bool isOne(String raw) => raw.trim().startsWith('roomtone://settings');

  /// Null for anything else a camera sees. Never throws.
  static SettingsTicket? tryParse(String raw) {
    try {
      if (!isOne(raw) || raw.length > 600) return null;
      final q = Uri.parse(raw.trim()).queryParameters;
      final port = int.tryParse(q['p'] ?? ''), id = q['t'] ?? '';
      final key = base64Url.decode(base64Url.normalize(q['k'] ?? ''));
      final addresses = [
        for (final a in (q['a'] ?? '').split(','))
          if (InternetAddress.tryParse(a)?.type == InternetAddressType.IPv4) a,
      ];
      if (q['v'] != _version ||
          port == null ||
          port < 1 ||
          port > 65535 ||
          key.length != keyBytes ||
          !RegExp(r'^[\w-]{8,64}$').hasMatch(id) ||
          addresses.isEmpty) {
        return null;
      }
      return SettingsTicket(
        addresses: addresses.take(_most).toList(),
        port: port,
        id: id,
        key: key,
      );
    } catch (_) {
      return null;
    }
  }
}

String _text(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// Why settings did not arrive.
enum LinkTrouble {
  /// This phone has no address another one could reach.
  noNetwork,

  /// Nobody answered: another WiFi, or the code is not on screen any more.
  unreachable,

  /// Something came that this app cannot read.
  unreadable,
}

class SettingsLinkException implements Exception {
  const SettingsLinkException(this.trouble);
  final LinkTrouble trouble;

  @override
  String toString() => 'SettingsLinkException(${trouble.name})';
}

/// Settings that wait on this phone until another one has fetched them.
abstract interface class SettingsOffer {
  /// For the QR code. Secret.
  String get code;

  /// Completes when another phone has fetched them; never when none does.
  Future<void> get delivered;

  /// Nobody can fetch them any more. A phone that is at it may finish.
  Future<void> close();
}

/// Settings straight from phone to phone over the WiFi both are on: the whole
/// file, encrypted with a key that only the QR code has.
class SettingsLink {
  const SettingsLink({
    this.addresses = lanIPv4Addresses,
    this.patience = const Duration(seconds: 5),
  });

  final Future<List<String>> Function() addresses;

  /// For a connection. Fetching may take three times as long.
  final Duration patience;

  static final _cipher = AesGcm.with256bits();
  static const _path = '$kPeerApiPrefix/settings';

  /// What sealing adds.
  static const _seal = 12 + 16;

  Future<SettingsOffer> offer(SettingsBundle bundle) async {
    final reachable = await addresses();
    if (reachable.isEmpty) {
      throw const SettingsLinkException(LinkTrouble.noNetwork);
    }
    final random = Random.secure();
    Uint8List some(int count) => Uint8List.fromList(
        [for (var i = 0; i < count; i++) random.nextInt(256)]);
    final id = _text(some(12)), key = some(SettingsTicket.keyBytes);
    final sealed = await _cipher.encrypt(
      bundle.toFile(),
      secretKey: SecretKey(key),
      aad: utf8.encode(id),
    );
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    appLog('SETTINGS', 'Offering settings on port ${server.port}');
    return _Offer(
      server,
      '$_path/$id',
      sealed.concatenation(),
      SettingsTicket(
        addresses: reachable,
        port: server.port,
        id: id,
        key: key,
      ).code,
    );
  }

  /// Throws a [SettingsLinkException] when they do not arrive.
  Future<SettingsBundle> fetch(SettingsTicket ticket) async {
    final client = HttpClient()
      ..connectionTimeout = patience
      ..findProxy = (_) => 'DIRECT';
    try {
      // Only one of the addresses may be on the WiFi both phones share.
      final got = Completer<SettingsBundle>();
      var left = ticket.addresses.length, unreadable = false;
      for (final address in ticket.addresses) {
        unawaited(_from(client, address, ticket).then((bundle) {
          if (!got.isCompleted) got.complete(bundle);
        }).catchError((Object e) {
          appLog('SETTINGS', 'No settings from $address: $e');
          unreadable |= e is SettingsLinkException;
          if (--left == 0 && !got.isCompleted) {
            got.completeError(SettingsLinkException(unreadable
                ? LinkTrouble.unreadable
                : LinkTrouble.unreachable));
          }
        }));
      }
      return await got.future.timeout(patience * 3,
          onTimeout: () =>
              throw const SettingsLinkException(LinkTrouble.unreachable));
    } finally {
      client.close(force: true);
    }
  }

  Future<SettingsBundle> _from(
      HttpClient client, String address, SettingsTicket ticket) async {
    final request = await client.getUrl(Uri(
        scheme: 'http',
        host: address,
        port: ticket.port,
        path: '$_path/${ticket.id}'));
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('status ${response.statusCode}');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final part in response) {
      bytes.add(part);
      if (bytes.length > SettingsBundle.maxBytes + _seal) {
        throw const SettingsLinkException(LinkTrouble.unreadable);
      }
    }
    final SettingsBundle? bundle;
    try {
      bundle = SettingsBundle.tryParse(await _cipher.decrypt(
        SecretBox.fromConcatenation(bytes.takeBytes(),
            nonceLength: 12, macLength: 16),
        secretKey: SecretKey(ticket.key),
        aad: utf8.encode(ticket.id),
      ));
    } catch (_) {
      throw const SettingsLinkException(LinkTrouble.unreadable);
    }
    return bundle ??
        (throw const SettingsLinkException(LinkTrouble.unreadable));
  }
}

class _Offer implements SettingsOffer {
  _Offer(this._server, this._path, this._sealed, this.code) {
    _server.listen(_answer, onError: (Object e) {
      appLog('SETTINGS', 'Offer: $e');
    });
  }

  final HttpServer _server;
  final String _path;
  final Uint8List _sealed;
  final _delivered = Completer<void>();

  @override
  final String code;

  @override
  Future<void> get delivered => _delivered.future;

  Future<void> _answer(HttpRequest request) async {
    try {
      final response = request.response..persistentConnection = false;
      if (request.method != 'GET' || request.uri.path != _path) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      response
        ..headers.contentType = ContentType.binary
        ..contentLength = _sealed.length
        ..add(_sealed);
      await response.close();
      appLog('SETTINGS', 'Settings fetched by another phone');
      if (!_delivered.isCompleted) _delivered.complete();
    } catch (e) {
      appLog('SETTINGS', 'Settings were not fetched: $e');
    }
  }

  @override
  Future<void> close() async {
    try {
      await _server.close();
    } catch (e) {
      appLog('SETTINGS', 'Closing the offer: $e');
    }
  }
}

final settingsLinkProvider =
    Provider<SettingsLink>((ref) => const SettingsLink());
