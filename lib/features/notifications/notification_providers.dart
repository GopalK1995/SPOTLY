import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/repositories/geofence_service.dart';
import '../../shared/repositories/notification_prefs.dart';
import '../../shared/repositories/notification_service.dart';
import '../auth/auth_providers.dart';
import '../explore/explore_providers.dart';
import '../friends/friend_providers.dart';
import 'nearby_fences.dart';

/// Overridden in `main()`, exactly as the database and auth providers are.
///
/// Throwing rather than defaulting to a no-op: a silent no-op implementation
/// would make "notifications do nothing" look like correct behaviour in every
/// test that forgot to override it.
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final notificationPrefsProvider = Provider<NotificationPrefs>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final geofenceServiceProvider = Provider<GeofenceService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// Applies the nearby rule to the operating system.
final nearbyFenceControllerProvider = Provider<NearbyFenceController>(
  (ref) => NearbyFenceController(
    geofences: ref.watch(geofenceServiceProvider),
    prefs: ref.watch(notificationPrefsProvider),
  ),
);

/// Registers or clears fences from whatever is true right now.
///
/// Gathers the four inputs [NearbyFenceController] needs from the providers
/// that already own them, so the settings screen does not have to know that
/// fences are derived from friends, animals and your own sightings.
///
/// Returns without touching the operating system when signed out: there are
/// no friends to derive fences from, and clearing here would fight the
/// controller's own off path.
/// Takes a [WidgetRef] rather than a [Ref]: the only caller is the settings
/// screen, and Riverpod 3 gives the two no common supertype to accept.
Future<void> refreshNearbyFences(WidgetRef ref) async {
  final me = ref.read(authRepositoryProvider).currentUser;
  if (me == null) return;

  final friends = await ref.read(friendsProvider.future);
  final animals = await ref.read(nearbyAnimalsProvider.future);
  final centre = await ref.read(mapCentreProvider.future);
  final confirmed = await ref
      .read(animalRepositoryProvider)
      .animalsSightedBy(me.id);

  await ref
      .read(nearbyFenceControllerProvider)
      .refresh(
        friends: friends,
        animals: animals,
        confirmedAnimalIds: confirmed,
        centre: centre,
      );
}
