import 'package:spotly/shared/repositories/onboarding_state_repository.dart';

class FakeOnboardingState implements OnboardingStateRepository {
  bool complete;
  FakeOnboardingState({this.complete = false});

  @override
  Future<bool> isComplete() async => complete;

  @override
  Future<void> markComplete() async => complete = true;
}
