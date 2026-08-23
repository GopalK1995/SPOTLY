import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/species.dart';

abstract interface class AnimalRepository {
  Future<List<Animal>> nearby({required GeoPoint centre, required double radiusMetres});
  Future<Animal?> byId(String id);
  Future<List<Species>> allSpecies();
}
