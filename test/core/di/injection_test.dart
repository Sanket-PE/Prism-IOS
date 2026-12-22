import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/core/di/injection.dart';
import 'package:prism_music/core/services/desktop_shortcuts_service.dart';

import '../../helpers/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    initTestHive('injection_test');
  });

  tearDown(() async {
    await getIt.reset();
  });

  group('DI Container (initializeDependencies)', () {
    test('calling initializeDependencies twice is idempotent and does not throw', () async {
      await initializeDependencies();
      await initializeDependencies();
      expect(getIt.isRegistered<DesktopShortcutsService>(), isTrue);
    });

    test('DesktopShortcutsService resolves as the same singleton across lookups', () async {
      await initializeDependencies();
      final first = getIt<DesktopShortcutsService>();
      final second = getIt<DesktopShortcutsService>();
      expect(identical(first, second), isTrue);
    });
  });
}
