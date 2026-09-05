import '../../shared/models/health_observation.dart';

/// A capture in progress, carried across the three screens.
///
/// Immutable so a half-finished draft cannot be mutated from two places, and
/// so "has the user actually chosen an observation?" stays answerable — a
/// nullable [health] is what makes the requirement enforceable.
class CaptureDraft {
  final String? photoPath;
  final String? speciesId;
  final String name;
  final String characteristics;
  final HealthObservation? health;

  const CaptureDraft({
    this.photoPath,
    this.speciesId,
    this.name = '',
    this.characteristics = '',
    this.health,
  });

  /// Everything PRD §11 marks as required. Characteristics are excluded
  /// deliberately: §11 says "optionally".
  bool get isComplete =>
      photoPath != null &&
      speciesId != null &&
      name.trim().isNotEmpty &&
      health != null;

  CaptureDraft copyWith({
    String? photoPath,
    String? speciesId,
    String? name,
    String? characteristics,
    HealthObservation? health,
  }) => CaptureDraft(
    photoPath: photoPath ?? this.photoPath,
    speciesId: speciesId ?? this.speciesId,
    name: name ?? this.name,
    characteristics: characteristics ?? this.characteristics,
    health: health ?? this.health,
  );
}
