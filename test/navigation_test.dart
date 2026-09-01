import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/main.dart';

void main() {
  testWidgets('shell shows four tabs and opens on Explore', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SpotlyApp()));
    await tester.pumpAndSettle();
    expect(find.text('Explore'), findsWidgets);
    expect(find.text('Discoveries'), findsWidgets);
    expect(find.text('Friends'), findsWidgets);
    expect(find.text('Profile'), findsWidgets);
  });
}
