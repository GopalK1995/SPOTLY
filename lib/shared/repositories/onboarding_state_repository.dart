/// Whether this device has finished the onboarding flow.
///
/// Deliberately NOT stored in Drift: this is device-local UI state that
/// will never sync, and Phase 8's sync loop iterates `sync_state` to decide
/// what to push. A row named `onboarding` in there would be a trap.
abstract interface class OnboardingStateRepository {
  Future<bool> isComplete();
  Future<void> markComplete();
}
