import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where [StorageService] keeps its string values.
abstract class KeyValueBackend {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<void> deleteAll();
}

/// The platform keystore via flutter_secure_storage: Android Keystore,
/// Apple Keychain, Windows DPAPI. Not used on Linux (see linux_storage.dart).
class SecureStorageBackend implements KeyValueBackend {
  const SecureStorageBackend();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}
