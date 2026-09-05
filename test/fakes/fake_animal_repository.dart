import 'package:spotly/shared/models/animal.dart';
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
}
