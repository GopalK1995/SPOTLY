import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotly/core/onboarding/prefs_onboarding_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reports false before onboarding and true after', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final state = PrefsOnboardingState(prefs);

    expect(await state.isComplete(), isFalse);
    await state.markComplete();
    expect(await state.isComplete(), isTrue);
  });

  test('reads a value written by a previous app run', () async {
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});
    final prefs = await SharedPreferences.getInstance();
    expect(await PrefsOnboardingState(prefs).isComplete(), isTrue);
  });
}
