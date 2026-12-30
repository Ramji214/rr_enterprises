import 'package:flutter_test/flutter_test.dart';
import 'package:rr_enterprises/app/app.dart';

void
main() {
  testWidgets(
    'RR Enterprises app loads',
    (
      WidgetTester tester,
    ) async {
      // Build the RR Enterprises application.
      await tester.pumpWidget(
        const RRApp(),
      );

      // Verify that the application loads on the splash screen.
      expect(
        find.text(
          'RR Enterprises',
        ),
        findsOneWidget,
      );
    },
  );
}
