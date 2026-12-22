import 'package:flutter_test/flutter_test.dart';
import 'package:prism_music/presentation/pages/home_tab.dart';

import 'helpers/fakes.dart';

void main() {
  testWidgets('HomeTab smoke renders cleanly', (WidgetTester tester) async {
    await pumpTestWidget(
      tester,
      const HomeTab(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(HomeTab), findsOneWidget);
    expect(find.text('Prism'), findsOneWidget);
  });
}
