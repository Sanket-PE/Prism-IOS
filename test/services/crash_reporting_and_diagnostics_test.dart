import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/services/crash_reporting_service.dart';
import 'package:prism_music/core/services/diagnostics_service.dart';
import 'package:prism_music/core/utils/pii_sanitizer.dart';

void main() {
  group('PiiSanitizer & Sentry DSN validation', () {
    test('redacts Basic, Bearer, X-Party-Pin, JSON client_secret, short query, IPv6, and paths', () {
      const raw =
          'Authorization: Basic dXNlcjpwYXNz '
          'Bearer eyJhbGciOiJIUzI1NiJ9.abc.def '
          'X-Party-Pin: 998877\n'
          '{"client_secret":"supersecret123"} '
          'https://host.local/api?pin=1234 '
          'from 2001:0db8:85a3:0000:0000:8a2e:0370:7334 '
          r'at C:\Users\alice\Music\song.mp3 '
          'and /data/user/0/com.prismmusic.app/files/token';

      final sanitized = PiiSanitizer.sanitize(raw);
      expect(sanitized, contains('Basic [REDACTED_TOKEN]'));
      expect(sanitized, contains('Bearer [REDACTED_TOKEN]'));
      expect(sanitized, contains('X-Party-Pin: [REDACTED]'));
      expect(sanitized, contains('"client_secret":"[REDACTED_SECRET]'));
      expect(sanitized, contains('?[REDACTED_PARAMS]'));
      expect(sanitized, contains('[REDACTED_IP]'));
      expect(sanitized, contains('[REDACTED_USER_PATH]'));
      expect(sanitized, isNot(contains('dXNlcjpwYXNz')));
      expect(sanitized, isNot(contains('supersecret123')));
      expect(sanitized, isNot(contains('998877')));
      expect(sanitized, isNot(contains('pin=1234')));
      expect(sanitized, isNot(contains('alice')));

      expect(CrashReportingService.sanitizeText(raw), equals(sanitized));
      expect(DiagnosticsService.sanitizeText(raw), equals(sanitized));
    });

    test('isValidSentryDsn rejects cleartext HTTP and loopback/private hosts', () {
      expect(
        CrashReportingService.isValidSentryDsn('http://key@o123.ingest.sentry.io/456'),
        isFalse,
      );
      expect(
        CrashReportingService.isValidSentryDsn('https://key@127.0.0.1/1'),
        isFalse,
      );
      expect(
        CrashReportingService.isValidSentryDsn('https://key@192.168.1.10/1'),
        isFalse,
      );
      expect(
        CrashReportingService.isValidSentryDsn('https://key@o123.ingest.sentry.io/456'),
        isTrue,
      );
    });
  });
}
