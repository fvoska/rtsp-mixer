import '../../../core/models/app_error.dart';

/// What to say when a console did not let us in: under the address or under
/// the key, always with what to do about it.
({String? address, String? key}) refusalWords({
  required AppErrorType? type,
  required String? message,
  required String address,
}) {
  final console = address.trim().isEmpty ? 'the console' : address.trim();
  return switch (type) {
    AppErrorType.connectionRefused => (
        address: 'Nothing answers at $console. Check the address, and that '
            'this phone is on the same Wi-Fi as the console.',
        key: null,
      ),
    AppErrorType.timeout => (
        address: '$console does not answer. Check the address, and that this '
            'phone is on the same Wi-Fi as the console.',
        key: null,
      ),
    AppErrorType.invalidCredentials => (
        address: null,
        key: 'The console does not accept this key. Copy the whole key, or '
            'create a new one in Protect.',
      ),
    AppErrorType.unknown => (
        address: 'The console gave an unexpected answer. Check that this is '
            'the address of a UniFi Protect console. Details below has what '
            'it said.',
        key: null,
      ),
    // A key that worked until now.
    null when message != null => (
        address: null,
        key: 'The console no longer accepts the saved key. Create a new one '
            'in Protect and paste it here.',
      ),
    null => (address: null, key: null),
  };
}
