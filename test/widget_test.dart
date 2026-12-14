// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:geoswap_mobile_radar/main.dart';

void main() {
  testWidgets('Geoswap Navigation Shell loads', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const GeoSwapApp());

    // Verify that our counter starts at 0.
    expect(find.text('GeoSwap Radar'), findsOneWidget);
    expect(find.text('Radar'), findsOneWidget);
    expect(find.text('Add Item'), findsOneWidget);
    expect(find.text('Negotiation'), findsOneWidget);
  });
}
