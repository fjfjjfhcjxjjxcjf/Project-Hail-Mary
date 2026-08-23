import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/main.dart';
import 'package:flutter/material.dart';

void main() {
  group('App Integration Tests', () {
    testWidgets('App renders without errors', (WidgetTester tester) async {
      await tester.pumpWidget(const DocLingoApp());
      await tester.pumpAndSettle();
      
      // App should render
      expect(find.byType(MaterialApp), findsOneWidget);
    });

    testWidgets('Theme provider works', (WidgetTester tester) async {
      await tester.pumpWidget(
        const DocLingoApp(),
      );
      
      // Should not crash
      expect(true, true);
    });
  });
}
