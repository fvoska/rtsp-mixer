import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../cameras/models/protect_camera.dart';
import '../helpers/peer_urls.dart';
import '../peer_protocol.dart';
import 'discovery.dart';
import 'peer_finder.dart';

/// Where a paired phone answers right now.
class PeerSighting {
  const PeerSighting(this.url, {this.onMobileData = false});

  /// The stream of the camera, at that address.
  final String url;

  /// The other phone pays for what it sends.
  final bool onMobileData;
}

/// Injectable so the player tests can stub "the host moved" without a network.
final peerAddressResolverProvider =
    Provider<PeerAddressResolver>((_) => resolvePeer);

/// Finds out where a paired phone is right now: on this network, or at one of
/// the addresses it once told, which is how it is found through a VPN.
///
/// Null when it answers nowhere. Never throws: when the search itself fails,
/// the last address is as good as any.
typedef PeerAddressResolver = Future<PeerSighting?> Function(
    ProtectCamera camera);

Future<PeerSighting?> resolvePeer(
  ProtectCamera camera, {
  Duration timeout = const Duration(seconds: 4),
  int targetPort = kPeerDiscoveryPort,
  Future<List<InternetAddress>> Function()? targets,
  PeerProbe? probe,
}) async {
  try {
    final hostId = camera.peerHostId;
    final current = camera.rtspsStreamUrls['stream'];
    if (hostId == null || hostId.isEmpty || current == null) return null;
    final uri = Uri.parse(current);
    final found = await findPeer(
      hostId: hostId,
      // What the phone told is in its order. The last address is only known to
      // have worked, wherever that was.
      addresses: {...camera.peerAddresses, uri.host}.toList(),
      ports: [uri.port, kPeerPreferredHttpPort],
      timeout: timeout,
      probe: probe,
      discover: () => DiscoveryScanner.findHost(
        hostId,
        timeout: timeout,
        targetPort: targetPort,
        targets: targets,
      ),
    );
    final name = camera.name ?? camera.id;
    if (found == null) {
      appLog('PEER', '$name: does not answer anywhere');
      return null;
    }
    final url = repointPeerUrl(current, found.address, found.port);
    if (url != current) {
      appLog('PEER', '$name: now at ${found.address}:${found.port}');
    }
    return PeerSighting(url, onMobileData: found.onMobileData);
  } catch (e) {
    appLog('PEER', 'resolvePeer failed (keeping last address): $e');
    final last = camera.rtspsStreamUrls['stream'];
    return last == null ? null : PeerSighting(last);
  }
}
