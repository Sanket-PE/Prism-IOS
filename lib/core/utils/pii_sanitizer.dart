/// Shared PII and secret redaction utility for crash logs and diagnostic exports.
class PiiSanitizer {
  PiiSanitizer._();

  static final List<(RegExp, String Function(Match))> _rules = [
    // Authorization headers (Bearer / Basic / Token / ApiKey)
    (
      RegExp(
        r'\b(Bearer|Basic|Token|ApiKey)\s+[A-Za-z0-9+/=._-]{6,}',
        caseSensitive: false,
      ),
      (m) => '${m.group(1)} [REDACTED_TOKEN]',
    ),
    // Standalone JWTs (header.payload.signature)
    (
      RegExp(r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b'),
      (_) => '[REDACTED_JWT]',
    ),
    // Sentry DSNs with embedded keys (https://key@host/id)
    (
      RegExp(r'https?://[^/\s@]+@[^\s/]+/\d+', caseSensitive: false),
      (_) => '[REDACTED_DSN]',
    ),
    // URL query strings (even short ones like ?pin=1234 or ?sk=abc)
    (
      RegExp(r'\?[A-Za-z0-9_=&%+.:\-/@~!*()]+'),
      (_) => '?[REDACTED_PARAMS]',
    ),
    // Sensitive HTTP headers
    (
      RegExp(
        r'\b(X-Party-Pin|X-Sentry-Auth|X-Api-Key|X-Auth-Token|X-Session-Key|Proxy-Authorization|Cookie|Set-Cookie)\s*:\s*[^\r\n]+',
        caseSensitive: false,
      ),
      (m) => '${m.group(1)}: [REDACTED]',
    ),
    // Non-standard Authorization header schemes not already redacted above
    (
      RegExp(
        r'\b(Authorization)\s*:(?!\s*(?:Bearer|Basic|Token|ApiKey)\s+\[REDACTED_TOKEN\])[^\r\n]+',
        caseSensitive: false,
      ),
      (m) => '${m.group(1)}: [REDACTED]',
    ),
    // JSON or key=value credentials/secrets/tokens/PINs (quoted values may contain spaces)
    (
      RegExp(
        r'''(["']?(?:password|passwd|pwd|client_secret|api_secret|api_key|api_sig|access_token|refresh_token|auth_token|session_key|session_id|private_key|csrf|secret|token|jwt|sk|pin)["']?\s*[:=]\s*)(?!\[REDACTED)("[^"]*"|'[^']*'|[^\s"',}&)\]]+)''',
        caseSensitive: false,
      ),
      (m) {
        final value = m.group(2) ?? '';
        if (value.startsWith('"') && value.endsWith('"') && value.length >= 2) {
          return '${m.group(1)}"[REDACTED_SECRET]"';
        }
        if (value.startsWith("'") && value.endsWith("'") && value.length >= 2) {
          return "${m.group(1)}'[REDACTED_SECRET]'";
        }
        return '${m.group(1)}[REDACTED_SECRET]';
      },
    ),
    // Email addresses
    (
      RegExp(r'[A-Za-z0-9_.+-]+@[A-Za-z0-9-]+\.[A-Za-z0-9-.]+'),
      (_) => '[REDACTED_EMAIL]',
    ),
    // IPv4 addresses
    (
      RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b'),
      (_) => '[REDACTED_IP]',
    ),
    // IPv6 addresses (full/compressed, excluding ISO HH:MM:SS timestamps)
    (
      RegExp(
        r'(?<![T\d])(?:(?:[0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}|(?:[0-9a-fA-F]{1,4}:){1,7}:|::(?:[0-9a-fA-F]{1,4}:){0,6}[0-9a-fA-F]{1,4}|(?:[0-9a-fA-F]{1,4}:){1,6}:[0-9a-fA-F]{1,4})\b(?!Z)',
      ),
      (_) => '[REDACTED_IP]',
    ),
    // Windows user paths (case-insensitive, supports spaces inside path)
    (
      RegExp(
        r'''[A-Za-z]:\\(?:Users|Documents|Downloads|AppData|Desktop|Music|Videos|OneDrive)\\[^\r\n"'`,)]+''',
        caseSensitive: false,
      ),
      (_) => '[REDACTED_USER_PATH]',
    ),
    // Unix / macOS / iOS / Android user & external storage paths
    (
      RegExp(
        r'''/(?:Users/[^/\r\n"'`,)]+|home/[^/\r\n"'`,)]+|var/mobile/Containers/[^\r\n"'`,)]+|data/user/\d+/[^\r\n"'`,)]+|storage/emulated/\d+/[^\r\n"'`,)]+|sdcard/[^\r\n"'`,)]+|mnt/[^\r\n"'`,)]+)''',
      ),
      (_) => '[REDACTED_USER_PATH]',
    ),
  ];

  static String sanitize(String text) {
    if (text.isEmpty) return text;
    var result = text;
    for (final (pattern, replacer) in _rules) {
      result = result.replaceAllMapped(pattern, replacer);
    }
    return result;
  }
}
