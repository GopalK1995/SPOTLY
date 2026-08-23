import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/species.dart';
import 'package:spotly/shared/repositories/animal_repository.dart';

class FakeAnimalRepository implements AnimalRepository {
  final List<Animal> animals;
  final List<Species> species;
  FakeAnimalRepository({this.animals = const [], this.species = const []});

  @override
  Future<List<Animal>> nearby({required GeoPoint centre, required double radiusMetres}) async
      => animals;
  @override
  Future<Animal?> byId(String id) async {
    for (final a in animals) {
      if (a.id == id) return a;
    }
    return null;
  }
  @override
  Future<List<Species>> allSpecies() async => species;
}
