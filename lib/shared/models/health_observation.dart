/// The four observation states from PRD §14.
///
/// Deliberately observational, never diagnostic: Spotly reports what a person
/// saw, and §14 forbids anything that reads as a medical conclusion.
///
/// [notSure] exists so the field can be required without ever being a wall —
/// a health field people can skip is a health field people skip, and §32's
/// aggregate community data would be worthless.
enum HealthObservation {
  healthy('Looks healthy'),
  needsAttention('Looks weak / needs attention'),
  injured('Visible injury'),
  notSure('Not sure');

  const HealthObservation(this.label);

  /// Shown to the user. Exact wording from §14.
  final String label;

  /// The mandatory §14 disclaimer. Exact wording — not paraphrasable.
  static const disclaimer =
      'Spotly observations are community observations and are not medical '
      'diagnoses.';
}
