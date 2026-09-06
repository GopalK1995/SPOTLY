import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/animal_profile.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/species.dart';
import 'package:spotly/shared/repositories/animal_repository.dart';

class FakeAnimalRepository implements AnimalRepository {
  final List<Animal> animals;
  final List<Species> species;
  FakeAnimalRepository({this.animals = const [], this.species = const []});

  @override
  Future<List<Animal>> nearby({
    required GeoPoint centre,
    required double radiusMetres,
  }) async => animals;
  @override
  Future<Animal?> byId(String id) async {
    for (final a in animals) {
      if (a.id == id) return a;
    }
    return null;
  }

  @override
  Future<List<Species>> allSpecies() async => species;

  /// Records what was published so tests can assert on it.
  final published = <({Animal animal, Sighting sighting})>[];

  @override
  Future<void> publish({
    required Animal animal,
    required Sighting sighting,
  }) async => published.add((animal: animal, sighting: sighting));

  /// Profiles the test supplies. Keyed by animal id; an id with no entry
  /// behaves like an animal that does not exist.
  final profiles = <String, AnimalProfile>{};

  /// Animals this fake reports as already sighted, keyed by user.
  final sightedBy = <String, Set<String>>{};

  @override
  Future<Set<String>> animalsSightedBy(String userId) async =>
      sightedBy[userId] ?? const {};

  @override
  Future<AnimalProfile?> profile(String animalId) async => profiles[animalId];

  /// Records what was confirmed so tests can assert on it.
  final confirmed = <Sighting>[];

  @override
  Future<void> confirmSighting(Sighting sighting) async =>
      confirmed.add(sighting);
}

/// Fails every call, for exercising the Explore screen's error state.
class ThrowingAnimalRepository implements AnimalRepository {
  @override
  Future<List<Animal>> nearby({
    required GeoPoint centre,
    required double radiusMetres,
  }) async => throw Exception('no database');
  @override
  Future<Animal?> byId(String id) async => throw Exception('no database');
  @override
  Future<List<Species>> allSpecies() async => throw Exception('no database');
  @override
  Future<void> publish({
    required Animal animal,
    required Sighting sighting,
  }) async => throw Exception('no database');
  @override
  Future<Set<String>> animalsSightedBy(String userId) async =>
      throw Exception('no database');
  @override
  Future<AnimalProfile?> profile(String animalId) async =>
      throw Exception('no database');
  @override
  Future<void> confirmSighting(Sighting sighting) async =>
      throw Exception('no database');
}
