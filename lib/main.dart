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
import 'core/database/seed_data.dart';
import 'core/location/geolocator_location_service.dart';
import 'core/maps/openfreemap_tile_provider.dart';
import 'core/onboarding/prefs_onboarding_state.dart';
import 'core/theme/app_theme.dart';
import 'features/animal/share_providers.dart';
import 'features/auth/auth_providers.dart';
import 'features/capture/capture_providers.dart';
import 'features/discoveries/collection_providers.dart';
import 'features/explore/explore_providers.dart';
import 'features/friends/friend_providers.dart';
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

  runApp(
    ProviderScope(
      overrides: [
        animalRepositoryProvider.overrideWithValue(DriftAnimalRepository(db)),
        collectionRepositoryProvider.overrideWithValue(
          DriftCollectionRepository(db),
        ),
        friendRepositoryProvider.overrideWithValue(DriftFriendRepository(db)),
        shareServiceProvider.overrideWithValue(const PlatformShareService()),
        shareCardRendererProvider.overrideWithValue(renderShareCard),
        locationServiceProvider.overrideWithValue(GeolocatorLocationService()),
        tileProviderProvider.overrideWithValue(const OpenFreeMapTileProvider()),
        photoStoreProvider.overrideWithValue(const FilePhotoStore()),
        placeNameServiceProvider.overrideWithValue(
          PlatformPlaceNameService(),
        ),
        authRepositoryProvider.overrideWithValue(
          SupabaseAuthRepository(Supabase.instance.client),
        ),
        signInHandoverProvider.overrideWithValue(FirstSignInHandover(db)),
        onboardingStateRepositoryProvider.overrideWithValue(onboarding),
        initialOnboardingCompleteProvider.overrideWithValue(onboardingDone),
      ],
      child: const SpotlyApp(),
    ),
  );
}

/// Spotly's root widget: themes the app and hands routing to
/// [appRouterProvider].
class SpotlyApp extends ConsumerWidget {
  const SpotlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Spotly',
      theme: AppTheme.light(),
      routerConfig: ref.watch(appRouterProvider),
      debugShowCheckedModeBanner: false,
    );
  }
}
