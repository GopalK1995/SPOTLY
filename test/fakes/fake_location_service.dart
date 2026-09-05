import 'package:spotly/core/location/location_service.dart';
import 'package:spotly/shared/models/geo_point.dart';

class FakeLocationService implements LocationService {
  final bool granted;
  final GeoPoint? position;

  /// How long `current()` takes to answer.
  ///
  /// Added in Phase 4 after device verification: on an emulator with no GPS
  /// fix, the real service took over thirty seconds to return, and the
  /// confirm sheet sat on a spinner the whole time. A fake that always
  /// answers instantly cannot catch that.
  final Duration delay;

  FakeLocationService({
    required this.granted,
    this.position,
    this.delay = Duration.zero,
  });

  @override
  Future<bool> ensurePermission() async => granted;

  @override
  Future<GeoPoint?> current() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return granted ? position : null;
  }
}
