import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('Cham TN 1239')),
        ),
      ),
    );
    expect(find.text('Cham TN 1239'), findsOneWidget);
  });
}
