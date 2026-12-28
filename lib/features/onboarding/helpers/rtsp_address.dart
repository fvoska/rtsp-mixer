/// What is wrong with a stream address a person typed, or null when it will do.
String? validateRtspAddress(String? value) {
  final address = value?.trim() ?? '';
  if (address.isEmpty) return 'Required';
  final uri = Uri.tryParse(address);
  if (uri == null ||
      (uri.scheme != 'rtsp' && uri.scheme != 'rtsps') ||
      uri.host.isEmpty) {
    return 'Enter a valid rtsp:// or rtsps:// URL';
  }
  return null;
}

/// The same for a field that may stay empty.
String? validateOptionalRtspAddress(String? value) =>
    (value?.trim() ?? '').isEmpty ? null : validateRtspAddress(value);
