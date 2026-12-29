/// [text] with everything taken out that would let someone listen in: logs are
/// made to be handed to others. Hosts and ports stay, they are what one looks
/// for when a camera cannot be reached.
String withoutSecrets(String text) => text
    // rtsp://user:password@host. A password may hold an @ or a slash itself.
    .replaceAllMapped(_login, (m) => '${m[1]}***@')
    // The token of a paired phone, and cameras that take the password as a
    // parameter.
    .replaceAllMapped(_parameter, (m) => '${m[1]}***')
    // Google: tokens of the backup.
    .replaceAll(_google, '***')
    // UniFi: whoever knows the alias of a stream can open it.
    .replaceAllMapped(
        _alias, (m) => '${m[1]}${m[2]!.substring(0, 3)}***');

final _login = RegExp(r'''\b([a-z][a-z0-9+.-]*://)[^\s"'<>]+@''',
    caseSensitive: false);
final _parameter = RegExp(
    r'''(?<![a-z])((?:token|api[_-]?key|key|password|passwd|pwd|pass|secret)=)[^\s&"'<>/_),]+''',
    caseSensitive: false);
final _google = RegExp(r'\b(?:ya29\.|1//0)[\w.-]{8,}');
final _alias = RegExp(
    r'''\b(rtsps?://[^/\s"'<>]+/)([a-z0-9]{12,})(?=$|[\s?"'<>),:;.\]])''',
    caseSensitive: false);
