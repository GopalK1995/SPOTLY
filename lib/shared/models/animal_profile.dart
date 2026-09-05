import 'animal.dart';
import 'health_observation.dart';
import 'sighting.dart';
import 'species.dart';

/// One line of an animal's journey: a sighting plus who recorded it.
///
/// The observer's *name* rather than their id, because the card shows
/// "Aug 25 — Arun spotted Bruno", and resolving ids in the widget layer would
/// mean the card querying the database itself.
class JourneyEntry {
  final Sighting sighting;
  final String observerName;

  const JourneyEntry({required this.sighting, required this.observerName});
}

/// Everything the animal card needs, in one object.
///
/// Assembled by a single `AnimalRepository.profile()` call rather than four
/// provider round-trips, so the card cannot render half-loaded.
class AnimalProfile {
  final Animal animal;
  final Species? species;

  /// Oldest first — the card reads top to bottom as a history.
  final List<JourneyEntry> journey;

  /// Distinct observers. Different from [sightingCount]: three sightings by
  /// two people is "3 sightings, 2 discoverers" (PRD §12).
  final int discovererCount;

  /// Every [HealthObservation] is present, including zeroes, so the card can
  /// render a complete row without deciding what a missing key means.
  final Map<HealthObservation, int> observations;

  /// Split from the discovery note on commas — see the Phase 4 spec.
  final List<String> characteristics;

  const AnimalProfile({
    required this.animal,
    required this.species,
    required this.journey,
    required this.discovererCount,
    required this.observations,
    required this.characteristics,
  });

  /// Derived, never stored. The stored column lied once already: 100 claimed
  /// sightings against 1 real row.
  int get sightingCount => journey.length;

  DateTime? get firstSpotted =>
      journey.isEmpty ? null : journey.first.sighting.observedAt;

  String? get firstDiscoverer =>
      journey.isEmpty ? null : journey.first.observerName;
}
