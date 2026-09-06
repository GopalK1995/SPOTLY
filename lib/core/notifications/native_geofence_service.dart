import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:native_geofence/native_geofence.dart';

import '../../shared/field_conduct.dart';
import '../../shared/models/spotly_notification.dart';
import '../../shared/repositories/geofence_service.dart';
import '../database/app_database.dart';
import 'local_notification_service.dart';

/// Fired by the operating system when a boundary is crossed.
///
/// Runs in a **background isolate**: no providers, no app state, and a second
/// Drift connection to the same file. Phase 8's sync must not assume it is the
/// only writer.
///
/// Top-level and `vm:entry-point` annotated, or the plugin cannot resolve its
/// handle after a reboot and every fence registered before the restart goes
/// quiet — a failure that looks exactly like "geofences do not work on this
/// phone".
///
/// [GeofenceCallbackParams] carries no arbitrary payload, so the fence id is
/// the only thing that crosses the isolate boundary. It is the animal id, and
/// everything else is looked up here.
@pragma('vm:entry-point')
Future<void> geofenceCallback(GeofenceCallbackParams params) async {
  if (params.event != GeofenceEvent.enter) return;

  final db = AppDatabase();
  try {
    final notifications = LocalNotificationService(onRoute: (_) {});
    await notifications.init();

    for (final fence in params.geofences) {
      final animal = await (db.select(
        db.animals,
      )..where((a) => a.id.equals(fence.id))).getSingleOrNull();
      if (animal == null) continue;

      final owner = await (db.select(
        db.users,
      )..where((u) => u.id.equals(animal.createdBy))).getSingleOrNull();

      await notifications.show(
        SpotlyNotification(
          id: 'nearby:${animal.id}',
          title: '${animal.name} is nearby',
          // No distance and no coordinate: positions are fuzzed ~150m, and a
          // notification is not where the app starts claiming precision.
          // §22's line rides along because this sends someone toward an
          // animal.
          body: owner == null
              ? FieldConduct.responsibly
              : '${owner.displayName} found this one. '
                    '${FieldConduct.responsibly}',
          route: '/animal/${animal.id}',
        ),
      );
    }
  } catch (e) {
    debugPrint('Geofence callback failed: $e');
  } finally {
    // The isolate is torn down after this returns; leaving the connection open
    // would hold a lock on the database file the app itself needs.
    await db.close();
  }
}

/// Hands fences to Android through `native_geofence`.
///
/// Permission goes through `geolocator` rather than `native_geofence`, which
/// exposes no permission API of its own. Background location is
/// [LocationPermission.always] specifically: `whileInUse` is granted far more
/// often and would let the app register fences that simply never fire.
class NativeGeofenceService implements GeofenceService {
  const NativeGeofenceService();

  Future<void> init() async {
    try {
      await NativeGeofenceManager.instance.initialize();
    } catch (e) {
      debugPrint('Geofencing unavailable: $e');
    }
  }

  @override
  Future<bool> hasPermission() async {
    try {
      return await Geolocator.checkPermission() == LocationPermission.always;
    } catch (e) {
      debugPrint('Could not read location permission: $e');
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      // Android asks in two steps: foreground first, then "allow all the
      // time" from system settings. Requesting once returns whileInUse at
      // best, so this reports honestly rather than pretending it succeeded.
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      return p == LocationPermission.always;
    } catch (e) {
      debugPrint('Could not request background location: $e');
      return false;
    }
  }

  @override
  Future<void> replaceAll(List<GeofenceRequest> requests) async {
    try {
      // Replace, not add: removing first is what stops fences accumulating
      // for animals that have since been confirmed.
      await NativeGeofenceManager.instance.removeAllGeofences();
      for (final r in requests) {
        await NativeGeofenceManager.instance.createGeofence(
          Geofence(
            id: r.id,
            location: Location(latitude: r.centre.lat, longitude: r.centre.lng),
            radiusMeters: r.radiusMetres,
            triggers: const {GeofenceEvent.enter},
            iosSettings: const IosGeofenceSettings(initialTrigger: true),
            androidSettings: const AndroidGeofenceSettings(
              initialTriggers: {GeofenceEvent.enter},
              // Five minutes rather than seconds. Responsiveness is a direct
              // battery trade, and nothing here is time critical: an animal
              // that was there five minutes ago is still worth walking to.
              notificationResponsiveness: Duration(minutes: 5),
            ),
          ),
          geofenceCallback,
        );
      }
    } catch (e) {
      debugPrint('Could not register geofences: $e');
    }
  }

  @override
  Future<void> clear() async {
    try {
      await NativeGeofenceManager.instance.removeAllGeofences();
    } catch (e) {
      debugPrint('Could not clear geofences: $e');
    }
  }
}
