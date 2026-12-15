import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsktm_nav/screens/map_screen.dart';

void main() {
  testWidgets('FSKTM map screen smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: FsktmMapScreen()));
    expect(find.text('FSKTM Level 1 Navigation'), findsOneWidget);
  });
}