import 'geo_point.dart';
import 'health_observation.dart';

/// One person's record of seeing one animal at one moment.
///
/// An animal's profile is built from these (PRD §12): the discoverer's own
/// sighting is the first, and Phase 6 appends confirmations from others.
///
/// [location] is already approximate by the time it reaches here — the exact
/// position is never stored. See `lib/shared/utils/approximate_location.dart`.
class Sighting {
  final String id;
  final String animalId;
  final String userId;
  final String? photoPath;
  final GeoPoint location;
  final HealthObservation health;
  final String? note;
  final DateTime observedAt;

  const Sighting({
    required this.id,
    required this.animalId,
    required this.userId,
    this.photoPath,
    required this.location,
    required this.health,
    this.note,
    required this.observedAt,
  });
}
