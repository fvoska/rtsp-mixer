import 'dart:async';

import '../models/discovered_host.dart';
import 'peer_pairing_client.dart';

/// Asks who answers at an address. Null when nobody does.
typedef PeerProbe = Future<DiscoveredHost?> Function(String address, int port);

/// Finds the phone [hostId] at whichever of [addresses] it can be reached right
/// now, trying all of them at once. [ports] likewise: the app may have got
/// another one since it was last seen.
///
/// Only an answer with the right id counts. Away from home someone else may
/// well sit at the same private address.
///
/// The first in [addresses] is the best one (at home the Wi-Fi rather than a
/// VPN), so an answer from another one waits [grace] for something better.
/// [discover] looks on the local network meanwhile; what it finds is best of
/// all. Never throws; null after [timeout].
Future<DiscoveredHost?> findPeer({
  required String hostId,
  required List<String> addresses,
  required List<int> ports,
  Duration timeout = const Duration(seconds: 4),
  Duration grace = const Duration(milliseconds: 300),
  PeerProbe? probe,
  Future<DiscoveredHost?> Function()? discover,
}) async {
  final ask = probe ?? PeerPairingClient(timeout: timeout).fetchInfo;
  final done = Completer<DiscoveredHost?>();
  DiscoveredHost? best;
  var bestRank = 1 << 30;
  Timer? waiting;

  void finish() {
    if (!done.isCompleted) done.complete(best);
  }

  Future<void> look(int rank, Future<DiscoveredHost?> Function() where) async {
    try {
      final host = await where();
      if (host == null || host.hostId != hostId || rank >= bestRank) return;
      best = host;
      bestRank = rank;
      // Nothing better can come.
      if (rank <= 0) return finish();
      waiting ??= Timer(grace, finish);
    } catch (_) {
      // Not there.
    }
  }

  final looks = [
    if (discover != null) look(-1, discover),
    for (final (rank, address) in addresses.indexed)
      for (final port in ports.toSet()) look(rank, () => ask(address, port)),
  ];
  unawaited(Future.wait(looks).then((_) => finish()));
  final deadline = Timer(timeout, finish);
  try {
    return await done.future;
  } finally {
    waiting?.cancel();
    deadline.cancel();
  }
}
