import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/auth/first_signin_handover.dart';
import 'core/auth/supabase_auth_repository.dart';
import 'core/camera/photo_store.dart';
import 'core/location/platform_place_name_service.dart';
import 'core/share/platform_share_service.dart';
import 'core/share/share_card_renderer.dart';
import 'core/database/app_database.dart';
import 'core/database/drift_animal_repository.dart';
import 'core/database/drift_collection_repository.dart';
import 'core/database/drift_friend_repository.dart';
import 'core/database/drift_progress_repository.dart';
import 'core/database/seed_data.dart';
import 'core/location/geolocator_location_service.dart';
import 'core/maps/openfreemap_tile_provider.dart';
import 'core/notifications/local_notification_service.dart';
import 'core/notifications/native_geofence_service.dart';
import 'core/sync/supabase_people_directory.dart';
import 'core/sync/supabase_sync_service.dart';
import 'core/sync/sync_backfill.dart';
import 'core/notifications/prefs_notification_prefs.dart';
import 'core/onboarding/prefs_onboarding_state.dart';
import 'core/theme/app_theme.dart';
import 'features/animal/share_providers.dart';
import 'features/auth/auth_providers.dart';
import 'features/capture/capture_providers.dart';
import 'features/discoveries/collection_providers.dart';
import 'features/explore/explore_providers.dart';
import 'features/friends/friend_providers.dart';
import 'features/notifications/notification_providers.dart';
import 'features/progress/progress_providers.dart';
import 'features/sync/sync_controller.dart';
import 'features/sync/sync_providers.dart';
import 'navigation/app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Restores any persisted session before the first frame, so the router's
  // very first redirect already knows whether we are signed in.
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  final db = AppDatabase();
  await seedIfEmpty(db);

  final prefs = await SharedPreferences.getInstance();
  final onboarding = PrefsOnboardingState(prefs);
  final onboardingDone = await onboarding.isComplete();

  // Tapping a notification has to reach the router, and the router lives in a
  // provider. So the container is built here rather than by `ProviderScope`,
  // and handed to `UncontrolledProviderScope` below: that is the only way the
  // plugin callback and the widget tree can share one container.
  //
  // `late` is load bearing. The service needs the callback at construction and
  // the callback needs the container, so one of the two has to be captured
  // before it is assigned. The closure does not run until a notification is
  // tapped, by which point the app has been on screen for some time.
  late final ProviderContainer container;
  final notifications = LocalNotificationService(
    onRoute: (route) => container.read(appRouterProvider).go(route),
  );
  await notifications.init();

  const fences = NativeGeofenceService();
  await fences.init();

  container = ProviderContainer(
    overrides: [
      animalRepositoryProvider.overrideWithValue(DriftAnimalRepository(db)),
      collectionRepositoryProvider.overrideWithValue(
        DriftCollectionRepository(db),
      ),
      friendRepositoryProvider.overrideWithValue(DriftFriendRepository(db)),
      progressRepositoryProvider.overrideWithValue(DriftProgressRepository(db)),
      peopleDirectoryProvider.overrideWithValue(
        SupabasePeopleDirectory(Supabase.instance.client, db),
      ),
      shareServiceProvider.overrideWithValue(const PlatformShareService()),
      shareCardRendererProvider.overrideWithValue(renderShareCard),
      locationServiceProvider.overrideWithValue(GeolocatorLocationService()),
      tileProviderProvider.overrideWithValue(const OpenFreeMapTileProvider()),
      photoStoreProvider.overrideWithValue(const FilePhotoStore()),
      placeNameServiceProvider.overrideWithValue(PlatformPlaceNameService()),
      authRepositoryProvider.overrideWithValue(
        SupabaseAuthRepository(Supabase.instance.client),
      ),
      signInHandoverProvider.overrideWithValue(FirstSignInHandover(db)),
      onboardingStateRepositoryProvider.overrideWithValue(onboarding),
      initialOnboardingCompleteProvider.overrideWithValue(onboardingDone),
      notificationServiceProvider.overrideWithValue(notifications),
      notificationPrefsProvider.overrideWithValue(
        PrefsNotificationPrefs(prefs),
      ),
      geofenceServiceProvider.overrideWithValue(fences),
      syncServiceProvider.overrideWithValue(
        SupabaseSyncService(Supabase.instance.client, db),
      ),
      syncBackfillProvider.overrideWithValue(SyncBackfill(db)),
    ],
  );

  runApp(
    UncontrolledProviderScope(container: container, child: const SpotlyApp()),
  );

  // Sync once the app is on screen.
  //
  // After runApp, not before: the queue is durable and the first frame is
  // what the user is waiting for. Unawaited for the same reason -- a slow
  // network must never be why the map takes ten seconds to appear.
  //
  // Without this, sync only ran when something was captured or when Profile
  // was opened, so a device holding queued work that was then simply used
  // would sit on it indefinitely.
  unawaited(container.read(syncControllerProvider.notifier).syncNow());
}

/// Spotly's root widget: themes the app and hands routing to
/// [appRouterProvider].
class SpotlyApp extends ConsumerWidget {
  const SpotlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Spotly',
      theme: AppTheme.dark(),
      routerConfig: ref.watch(appRouterProvider),
      debugShowCheckedModeBanner: false,
    );
  }
}
