import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/database/app_database.dart';
import 'core/database/drift_animal_repository.dart';
import 'core/database/seed_data.dart';
import 'core/location/geolocator_location_service.dart';
import 'core/maps/protomaps_tile_provider.dart';
import 'core/theme/app_theme.dart';
import 'features/explore/explore_providers.dart';
import 'navigation/app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final db = AppDatabase();
  await seedIfEmpty(db);

  runApp(ProviderScope(
    overrides: [
      animalRepositoryProvider.overrideWithValue(DriftAnimalRepository(db)),
      locationServiceProvider.overrideWithValue(GeolocatorLocationService()),
      tileProviderProvider.overrideWithValue(const ProtomapsTileProvider()),
    ],
    child: const SpotlyApp(),
  ));
}

/// Spotly's root widget: themes the app and hands routing to [appRouter].
class SpotlyApp extends StatelessWidget {
  const SpotlyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Spotly',
      theme: AppTheme.light(),
      routerConfig: appRouter,
      debugShowCheckedModeBanner: false,
    );
  }
}
