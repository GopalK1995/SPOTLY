import '../../shared/models/animal.dart';
import '../../shared/models/friend.dart';
import '../../shared/models/geo_point.dart';
import '../../shared/repositories/geofence_service.dart';
import '../../shared/repositories/notification_prefs.dart';
import '../../shared/utils/distance_bucket.dart';

/// Well under Android's 100-per-app limit.
///
/// Each fence costs battery, and the value is in the nearest few: a nudge
/// about the twentieth-closest animal is not a nudge.
const maxFences = 20;

/// Comfortably wider than `approximate()`'s ~150m displacement, so a crossing
/// means "you are near this animal" rather than "you are near where we moved
/// it to".
const fenceRadiusMetres = 400.0;

/// Which animals are worth waking the app for.
///
/// Friends' animals you have not confirmed, nearest first. Pure, so the rule
/// is fully testable without an operating system.
List<GeofenceRequest> fencesFor({
  required List<Friend> friends,
  required List<Animal> animals,
  required Set<String> confirmedAnimalIds,
  required GeoPoint centre,
}) {
  if (friends.isEmpty) return const [];
  final friendIds = {for (final f in friends) f.user.id};

  final candidates =
      [
        for (final a in animals)
          if (a.createdBy != null &&
              friendIds.contains(a.createdBy) &&
              !confirmedAnimalIds.contains(a.id))
            a,
      ]..sort(
        (x, y) => metresBetween(
          centre,
          x.approxLocation,
        ).compareTo(metresBetween(centre, y.approxLocation)),
      );

  return [
    for (final a in candidates.take(maxFences))
      GeofenceRequest(
        id: a.id,
        centre: a.approxLocation,
        radiusMetres: fenceRadiusMetres,
      ),
  ];
}

/// Applies [fencesFor] to the operating system, or clears it.
///
/// **Nothing is registered while the switch is off.** Monitoring a location
/// the user declined is a breach, not a bug.
class NearbyFenceController {
  final GeofenceService geofences;
  final NotificationPrefs prefs;

  const NearbyFenceController({required this.geofences, required this.prefs});

  Future<void> refresh({
    required List<Friend> friends,
    required List<Animal> animals,
    required Set<String> confirmedAnimalIds,
    required GeoPoint centre,
  }) async {
    if (!await prefs.isEnabled(NotificationChannel.nearby)) {
      await geofences.clear();
      return;
    }
    // Permission can be revoked in system settings while the switch stays on.
    if (!await geofences.hasPermission()) {
      await geofences.clear();
      return;
    }
    await geofences.replaceAll(
      fencesFor(
        friends: friends,
        animals: animals,
        confirmedAnimalIds: confirmedAnimalIds,
        centre: centre,
      ),
    );
  }
}
