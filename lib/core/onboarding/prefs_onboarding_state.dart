import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/repositories/onboarding_state_repository.dart';

/// Stores the onboarding-complete flag in [SharedPreferences].
///
/// Takes an already-resolved [SharedPreferences] rather than calling
/// `getInstance()` itself, so `main()` can load it once and tests can
/// inject mock initial values.
class PrefsOnboardingState implements OnboardingStateRepository {
  static const _key = 'onboarding_complete';

  final SharedPreferences _prefs;
  const PrefsOnboardingState(this._prefs);

  @override
  Future<bool> isComplete() async => _prefs.getBool(_key) ?? false;

  @override
  Future<void> markComplete() async => _prefs.setBool(_key, true);
}
