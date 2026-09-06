import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/repositories/place_name_service.dart';

class FakePlaceNameService implements PlaceNameService {
  final String? place;
  final bool throws;
  final Duration delay;

  /// Records what it was asked about, so a test can assert the *approximate*
  /// point was passed rather than the exact one.
  final asked = <GeoPoint>[];

  FakePlaceNameService({
    this.place,
    this.throws = false,
    this.delay = Duration.zero,
  });

  @override
  Future<String?> describe(GeoPoint point) async {
    asked.add(point);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    // Deliberately returns null rather than rethrowing: the contract is that
    // this never fails a capture.
    if (throws) return null;
    return place;
  }
}
