import 'dart:io';

import '../../../core/logging/app_logger.dart';

/// Through what another phone can reach an address of this one. In the order
/// in which it should be tried.
enum AddressKind {
  /// Wi-Fi, a cable, or the hotspot of this phone.
  local,

  /// Tailscale, WireGuard or another VPN: reaches phones that are far away.
  vpn,

  /// The mobile network itself. Carriers let nobody in from outside.
  mobile,
}

/// An IPv4 address of this device.
class LocalAddress {
  const LocalAddress(this.address, this.kind);

  final String address;
  final AddressKind kind;

  @override
  bool operator ==(Object other) =>
      other is LocalAddress && other.address == address && other.kind == kind;

  @override
  int get hashCode => Object.hash(address, kind);

  @override
  String toString() => '$address (${kind.name})';
}

final _mobile = RegExp(r'^(v4-)?(rmnet|r_rmnet|ccmni|pdp|wwan|seth|clat)');
final _vpn =
    RegExp(r'^(tun|tap|utun|ppp|wg|ipsec|zt|nebula)|tailscale|wireguard|vpn');

/// Told from the name of the interface, never from the address: carriers use
/// the same 100.64.0.0/10 as Tailscale. An unknown name counts as local, so
/// that nobody is told a phone cannot be reached when it can.
AddressKind addressKindOf(String interface) {
  final name = interface.toLowerCase();
  if (_mobile.hasMatch(name)) return AddressKind.mobile;
  if (_vpn.hasMatch(name)) return AddressKind.vpn;
  return AddressKind.local;
}

/// Home networks first among addresses of one kind.
int _rank(String a) {
  if (a.startsWith('192.168.')) return 0;
  if (a.startsWith('10.')) return 1;
  if (RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(a)) return 2;
  return 3;
}

/// [found] in the order in which another phone should try them.
List<LocalAddress> sortedAddresses(Iterable<LocalAddress> found) =>
    found.toList()
      ..sort((x, y) {
        final kind = x.kind.index.compareTo(y.kind.index);
        if (kind != 0) return kind;
        final rank = _rank(x.address).compareTo(_rank(y.address));
        return rank != 0 ? rank : x.address.compareTo(y.address);
      });

/// The IPv4 addresses of this device, best first. Never throws; may be empty.
Future<List<LocalAddress>> localAddresses() async {
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      includeLinkLocal: false,
      type: InternetAddressType.IPv4,
    );
    return sortedAddresses([
      for (final i in interfaces)
        for (final a in i.addresses)
          if (!a.isLoopback && !a.isLinkLocal)
            LocalAddress(a.address, addressKindOf(i.name)),
    ]);
  } catch (e) {
    appLog('DISCOVERY', 'NetworkInterface.list failed: $e');
    return const [];
  }
}
