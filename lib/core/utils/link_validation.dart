/// Exact-host (or subdomain) matching for untrusted user-supplied links.
///
/// Host checks must never be substring-based: `spotify.link.evil.com`,
/// `evil-spotify.link` and `notspotify.link.example` all *contain* a
/// Spotify-looking fragment but are attacker-controlled domains.
library;

import 'dart:io';

/// Normalizes a URI host (lowercase, trimmed, trailing DNS root dot removed).
String _normalizeHost(String host) {
  var h = host.trim().toLowerCase();
  if (h.endsWith('.')) {
    h = h.substring(0, h.length - 1);
  }
  return h;
}

/// True when [host] equals [baseHost] exactly or is one of its subdomains.
bool isHostOrSubdomain(String host, String baseHost) {
  final h = _normalizeHost(host);
  final b = _normalizeHost(baseHost);
  if (h.isEmpty || b.isEmpty) return false;
  return h == b || h.endsWith('.$b');
}

/// True ONLY for non-loopback RFC1918 private LAN IPv4 addresses
/// (10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16).
bool isPrivateLanIpv4(String host) {
  final addr = InternetAddress.tryParse(_normalizeHost(host));
  if (addr == null || addr.type != InternetAddressType.IPv4) return false;
  final b = addr.rawAddress;
  if (b[0] == 10) return true;
  if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
  if (b[0] == 192 && b[1] == 168) return true;
  return false;
}

/// True when [host] points to loopback, private LAN, link-local, or unspecified
/// addresses that public artwork/stream URLs must never target (SSRF guard).
bool isBlockedLocalOrPrivateHost(String host) {
  var h = _normalizeHost(host);
  // Strip IPv6 zone identifiers (e.g., fe80::1%eth0)
  final zoneIdx = h.indexOf('%');
  if (zoneIdx != -1) {
    h = h.substring(0, zoneIdx);
  }
  if (h.isEmpty ||
      h == 'localhost' ||
      h.endsWith('.localhost') ||
      h.endsWith('.local') ||
      h.endsWith('.internal')) {
    return true;
  }
  // Reject non-dotted integer / hex / octal IPv4 obfuscations (e.g. 2130706433, 0x7f000001)
  if (RegExp(r'^(0x[0-9a-f]+|\d+)$').hasMatch(h)) return true;
  final addr = InternetAddress.tryParse(h);
  if (addr == null) return false;
  if (addr.isLoopback || addr.isLinkLocal || addr.isMulticast) return true;
  if (addr.type == InternetAddressType.IPv4) {
    final b = addr.rawAddress;
    if (b[0] == 0 || b[0] == 127) return true;
    if (b[0] == 169 && b[1] == 254) return true;
    if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return true; // CGNAT
    if (b[0] == 192 && b[1] == 0 && (b[2] == 0 || b[2] == 2)) return true;
    if (b[0] == 198 && (b[1] == 18 || b[1] == 19)) return true;
    if (b[0] == 198 && b[1] == 51 && b[2] == 100) return true;
    if (b[0] == 203 && b[1] == 0 && b[2] == 113) return true;
    if (b[0] >= 240) return true; // Reserved / broadcast
    return isPrivateLanIpv4(h);
  }
  // IPv6: block unspecified (::), ULA (fc00::/7), NAT64 (64:ff9b::/96), 6to4 (2002::/16),
  // and IPv4-mapped (::ffff:...)
  final b = addr.rawAddress;
  if (b.every((byte) => byte == 0)) return true;
  if ((b[0] & 0xfe) == 0xfc) return true;
  if (b[0] == 0x00 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b) return true;
  if (b[0] == 0x20 && b[1] == 0x02) return true;
  final isIpv4Mapped = b.sublist(0, 10).every((x) => x == 0) &&
      b[10] == 0xff &&
      b[11] == 0xff;
  if (isIpv4Mapped) {
    final mapped = '${b[12]}.${b[13]}.${b[14]}.${b[15]}';
    return isBlockedLocalOrPrivateHost(mapped);
  }
  return false;
}

/// True when [rawUrl] is a strict HTTPS public URL (blocks LAN/loopback SSRF).
bool isSafePublicHttpsUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || !uri.isScheme('https')) return false;
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
  if (uri.hasPort && uri.port != 443) return false;
  return !isBlockedLocalOrPrivateHost(uri.host);
}

/// Hosts that legitimately carry Spotify playlist links the app resolves.
bool isSpotifyPlaylistHost(String host) {
  final h = _normalizeHost(host);
  return h == 'open.spotify.com' || h == 'spotify.com' || h == 'www.spotify.com';
}

/// spotify.link short links (exact host only).
bool isSpotifyShortLinkHost(String host) =>
    _normalizeHost(host) == 'spotify.link';

/// A followed spotify.link redirect is only trusted when it lands on the
/// Spotify embed host over HTTPS — never on another domain the redirect
/// chain may have been pointed at.
bool isTrustedSpotifyRedirectTarget(Uri uri) {
  if (!uri.isScheme('https')) return false;
  if (uri.userInfo.isNotEmpty) return false;
  if (uri.hasPort && uri.port != 443) return false;
  return _normalizeHost(uri.host) == 'open.spotify.com';
}

/// Hosts that legitimately carry YouTube playlist links the app imports.
bool isYouTubePlaylistHost(String host) {
  const allowed = {
    'youtube.com',
    'www.youtube.com',
    'music.youtube.com',
    'm.youtube.com',
    'youtu.be',
  };
  return allowed.contains(_normalizeHost(host));
}

/// Hosts that legitimately carry Apple Music playlist links the app imports.
bool isAppleMusicPlaylistHost(String host) {
  const allowed = {
    'music.apple.com',
    'itunes.apple.com',
    'geo.music.apple.com',
    'beta.music.apple.com',
  };
  return allowed.contains(_normalizeHost(host));
}
