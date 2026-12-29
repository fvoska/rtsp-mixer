import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../cameras/providers/camera_provider.dart';
import '../../onboarding/services/setup_permissions.dart';
import '../../peer/helpers/peer_urls.dart';
import '../../peer/models/battery_status.dart';
import '../../peer/providers/peer_host_provider.dart';
import '../../peer/services/peer_address_resolver.dart';
import '../../peer/services/peer_level_poller.dart';

/// Whether this phone has nothing but mobile data.
final onMobileDataProvider =
    Provider<Future<bool> Function()>((_) => () async {
          final kinds = await Connectivity().checkConnectivity();
          return kinds.contains(ConnectivityResult.mobile) &&
              !kinds.contains(ConnectivityResult.wifi) &&
              !kinds.contains(ConnectivityResult.ethernet);
        });

/// Asks a phone about itself, at its status address.
final phoneStatusProvider = Provider<Future<Map<String, dynamic>?> Function(
    String url)>((_) =>
    (url) => PeerLevelPoller.fetchStatus(url, const Duration(seconds: 3)));

/// What about this phone could spoil the night.
class ThisPhone {
  const ThisPhone({
    this.battery,
    this.onMobileData = false,
    this.notificationsAllowed = true,
    this.mayRunAllNight = true,
  });

  /// Null where there is none, or nobody knows.
  final BatteryStatus? battery;
  final bool onMobileData;
  final bool notificationsAllowed;

  /// Android leaves the app alone while the screen is off.
  final bool mayRunAllNight;
}

/// Read anew with every invalidate. Never fails: what cannot be read is no
/// reason to worry anybody.
final thisPhoneProvider = FutureProvider.autoDispose<ThisPhone>((ref) async {
  final battery = ref.read(batterySourceProvider);
  final permissions = ref.read(setupPermissionsProvider);
  final mobile = ref.read(onMobileDataProvider);
  Future<T> tryTo<T>(Future<T> Function() read, T otherwise) async {
    try {
      return await read().timeout(const Duration(seconds: 3));
    } catch (e) {
      appLog('LANDING', 'Not known (continuing): $e');
      return otherwise;
    }
  }

  final (charge, isMobile, notifications, allNight) = await (
    tryTo(battery.read, null),
    tryTo(mobile, false),
    tryTo(permissions.notificationsAllowed, true),
    tryTo(permissions.batteryAllowed, true),
  ).wait;
  return ThisPhone(
    battery: charge,
    onMobileData: isMobile,
    notificationsAllowed: notifications,
    mayRunAllNight: allNight,
  );
});

/// A paired phone as it answered just now.
class PairedPhone {
  const PairedPhone({required this.answers, this.battery});

  final bool answers;
  final BatteryStatus? battery;
}

/// All paired phones by camera id, asked at once. Finds them wherever they are,
/// so that listening afterwards starts without a search. Never fails.
final pairedPhonesProvider =
    FutureProvider.autoDispose<Map<String, PairedPhone>>((ref) async {
  final phones = [
    for (final c in ref.read(cameraNotifierProvider).value?.cameras ?? const [])
      if (c.isPeer) c,
  ];
  final find = ref.read(peerAddressResolverProvider);
  final ask = ref.read(phoneStatusProvider);
  final cameras = ref.read(cameraNotifierProvider.notifier);
  final asked = await Future.wait([
    for (final phone in phones)
      () async {
        try {
          final url = (await find(phone))?.url;
          final status = peerStatusUrlFromStream(url);
          if (url == null || status == null) {
            return const PairedPhone(answers: false);
          }
          await cameras.updatePeerCameraUrl(phone.id, url);
          Map<String, dynamic>? told;
          try {
            told = await ask(status);
          } catch (_) {
            // It is there; that is what matters.
          }
          await cameras.updatePeerAddresses(
              phone.id, knownAddresses(told?['addresses']));
          return PairedPhone(
            answers: true,
            battery: BatteryStatus.tryFromJson(told?['battery']),
          );
        } catch (e) {
          appLog('LANDING', 'A phone could not be asked: $e');
          return const PairedPhone(answers: false);
        }
      }(),
  ]);
  return {for (final (i, phone) in phones.indexed) phone.id: asked[i]};
});
