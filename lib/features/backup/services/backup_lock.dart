import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

/// How much work it is to make a key from a password, so that guessing one is
/// slow. Stored with what is locked: it may grow later.
@immutable
class LockCost {
  const LockCost({required this.memory, required this.passes});

  /// In KiB. What OWASP names as the least for Argon2id.
  static const usual = LockCost(memory: 19 * 1024, passes: 2);

  final int memory, passes;

  /// A backup is input from outside: it must not make a phone work for hours.
  bool get isSane =>
      memory >= 8 && memory <= 128 * 1024 && passes >= 1 && passes <= 10;
}

/// What only the right password opens.
@immutable
class LockedBox {
  const LockedBox({required this.salt, required this.cost, required this.data});

  final Uint8List salt;
  final LockCost cost;

  /// Nonce, then what is sealed, then its MAC.
  final Uint8List data;

  Map<String, dynamic> toJson() => {
        'kdf': 'argon2id',
        'memory': cost.memory,
        'passes': cost.passes,
        'salt': base64Encode(salt),
        'data': base64Encode(data),
      };

  /// Null for anything that is not one. Never throws.
  static LockedBox? fromJson(Object? raw) {
    if (raw is! Map || raw['kdf'] != 'argon2id') return null;
    try {
      final cost = LockCost(
          memory: raw['memory'] as int, passes: raw['passes'] as int);
      final salt = base64Decode(raw['salt'] as String);
      if (!cost.isSane || salt.length < 16 || salt.length > 64) return null;
      return LockedBox(
          salt: salt, cost: cost, data: base64Decode(raw['data'] as String));
    } catch (_) {
      return null;
    }
  }
}

/// The key made from a password. The device keeps it so that backups need
/// nobody; the password itself is kept nowhere. Secret, never log it.
@immutable
class BackupKey {
  const BackupKey._(this._bytes, this.salt, this.cost);

  /// People remember passwords, they do not remember keys.
  static const minPassword = 8;

  static final _cipher = AesGcm.with256bits();
  static const _nonce = 12, _mac = 16;

  final Uint8List _bytes;
  final Uint8List salt;
  final LockCost cost;

  /// The key for [box], or for something new. Takes about a second, on an
  /// isolate of its own.
  static Future<BackupKey> fromPassword(
    String password, {
    LockedBox? box,
    LockCost cost = LockCost.usual,
  }) async {
    final random = Random.secure();
    final salt = box?.salt ??
        Uint8List.fromList([for (var i = 0; i < 16; i++) random.nextInt(256)]);
    final used = box?.cost ?? cost;
    final bytes = await compute(_derive, (password, salt, used));
    return BackupKey._(bytes, salt, used);
  }

  /// For tests: the same without an isolate, which a fake clock never sees
  /// finish.
  @visibleForTesting
  static Future<BackupKey> cheap(String password, {LockedBox? box}) async {
    final salt = box?.salt ?? Uint8List(16);
    final cost = box?.cost ?? const LockCost(memory: 8, passes: 1);
    return BackupKey._(await _derive((password, salt, cost)), salt, cost);
  }

  static Future<Uint8List> _derive((String, Uint8List, LockCost) from) async {
    final (password, salt, cost) = from;
    final key = await Argon2id(
      parallelism: 1,
      memory: cost.memory,
      iterations: cost.passes,
      hashLength: 32,
    ).deriveKeyFromPassword(password: password, nonce: salt);
    return Uint8List.fromList(await key.extractBytes());
  }

  List<int> get _about =>
      utf8.encode('roomtone-backup-1 ${cost.memory} ${cost.passes} '
          '${base64Encode(salt)}');

  Future<LockedBox> seal(List<int> clear) async {
    final sealed =
        await _cipher.encrypt(clear, secretKey: SecretKey(_bytes), aad: _about);
    return LockedBox(salt: salt, cost: cost, data: sealed.concatenation());
  }

  /// Null when this is not the key of [box], or somebody changed it.
  Future<List<int>?> open(LockedBox box) async {
    try {
      return await _cipher.decrypt(
        SecretBox.fromConcatenation(box.data,
            nonceLength: _nonce, macLength: _mac),
        secretKey: SecretKey(_bytes),
        aad: _about,
      );
    } catch (_) {
      return null;
    }
  }

  /// For the secure storage of this device only.
  Map<String, dynamic> toJson() => {
        'key': base64Encode(_bytes),
        'salt': base64Encode(salt),
        'memory': cost.memory,
        'passes': cost.passes,
      };

  static BackupKey? fromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      final bytes = base64Decode(raw['key'] as String);
      if (bytes.length != 32) return null;
      return BackupKey._(
        bytes,
        base64Decode(raw['salt'] as String),
        LockCost(memory: raw['memory'] as int, passes: raw['passes'] as int),
      );
    } catch (_) {
      return null;
    }
  }
}
