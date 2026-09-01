// Smoke test: the app boots into the shell without throwing.
//
// The default Flutter counter demo this file used to test was replaced by
// SpotlyApp in Task 8. Tab-level navigation behaviour is covered by
// test/navigation_test.dart; this test just confirms the app renders.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:spotly/main.dart';

void main() {
  testWidgets('SpotlyApp boots and shows the bottom navigation bar',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: SpotlyApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
