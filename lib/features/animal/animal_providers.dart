import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/animal_profile.dart';
import '../explore/explore_providers.dart';

/// One animal's full card, by id.
///
/// A family rather than a plain provider because Phase 5's Discoveries grid
/// opens cards for many animals, and each needs its own cache entry.
///
/// Reuses `animalRepositoryProvider` from Explore rather than declaring a
/// second one: two providers for one repository means two overrides in
/// `main()` and, eventually, one of them forgotten.
final animalProfileProvider = FutureProvider.family<AnimalProfile?, String>((
  ref,
  animalId,
) {
  return ref.watch(animalRepositoryProvider).profile(animalId);
});
