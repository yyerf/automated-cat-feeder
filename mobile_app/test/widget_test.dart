import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_app/main.dart';

void main() {
  testWidgets('builds feeder shell', (WidgetTester tester) async {
    await tester.pumpWidget(const FeederApp());

    expect(find.byType(FeederHome), findsOneWidget);
  });
}
