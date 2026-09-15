/// Product copy that must read identically everywhere it appears.
///
/// §22 fixes the wording, so it lives in one place rather than being retyped:
/// two near-identical versions of a safety line is how one of them drifts.
///
/// In `shared/` rather than beside the widget that first used it, because the
/// geofence callback runs in a background isolate inside `core/`, and `core/`
/// importing a feature widget would invert the dependency the architecture
/// test exists to protect.
abstract final class FieldConduct {
  static const responsibly = 'Observe responsibly. Do not disturb animals.';
}
