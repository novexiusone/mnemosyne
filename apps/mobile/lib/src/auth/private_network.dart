import 'dart:io';

/// Whether [host] stays inside the user's own network: this device or a
/// private or link-local IP address. Plain HTTP is accepted only for these.
bool isPrivateNetworkHost(String host) {
  if (host == 'localhost') return true;
  final address = InternetAddress.tryParse(host);
  if (address == null) return false;
  if (address.isLoopback || address.isLinkLocal) return true;
  if (address.type != InternetAddressType.IPv4) return false;
  final [first, second, ...] = address.rawAddress;
  return first == 10 ||
      (first == 172 && second >= 16 && second <= 31) ||
      (first == 192 && second == 168);
}
