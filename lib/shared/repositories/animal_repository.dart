import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/animal_profile.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/species.dart';

abstract interface class AnimalRepository {
  Future<List<Animal>> nearby({
    required GeoPoint centre,
    required double radiusMetres,
  });
  Future<Animal?> byId(String id);
  Future<List<Species>> allSpecies();

  /// Writes a new discovery: the animal and its first sighting, together.
  ///
  /// Both rows or neither. An animal with no sighting is a profile with an
  /// empty history that nothing later notices is broken.
  Future<void> publish({required Animal animal, required Sighting sighting});

  /// Records that someone found an animal that already exists (§13).
  ///
  /// Separate from [publish] because there is no animal to insert — and
  /// because the two carry different risks: publish creates, this appends.
  Future<void> confirmSighting(Sighting sighting);

  /// The ids of animals [userId] has already recorded a sighting for.
  ///
  /// A set, not a list: every caller asks "is this one in it", and the only
  /// caller so far asks that once per nearby animal.
  ///
  /// Exists so geofencing can skip animals you have already confirmed.
  /// Without it the nearby alert would keep nudging you toward an animal you
  /// have already been to, which is the fastest way to make someone turn the
  /// whole feature off.
  Future<Set<String>> animalsSightedBy(String userId);

  /// Everything the animal card shows, in one call. Null when the animal does
  /// not exist.
  ///
  /// One call rather than four, so the card cannot render half-loaded — and so
  /// the counts it shows are all read from the same instant.
  Future<AnimalProfile?> profile(String animalId);
}
