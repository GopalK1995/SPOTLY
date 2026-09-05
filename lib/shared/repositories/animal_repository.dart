import 'package:spotly/shared/models/animal.dart';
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
}
