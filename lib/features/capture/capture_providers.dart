import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/health_observation.dart';
import '../../shared/repositories/photo_store.dart';
import '../../shared/repositories/place_name_service.dart';
import 'capture_draft.dart';

/// Overridden in `main()` with `FilePhotoStore`. Interface only here — no
/// vendor imports in feature code.
final photoStoreProvider = Provider<PhotoStore>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// Overridden in `main()` with `PlatformPlaceNameService`. Interface only
/// here — no vendor imports in feature code.
final placeNameServiceProvider = Provider<PlaceNameService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

class CaptureDraftNotifier extends Notifier<CaptureDraft> {
  /// Tests start from "photo already taken", which `flutter_test` cannot
  /// produce because it has no camera. An injected initial value is the seam;
  /// mutating `state` before `build()` has run throws.
  CaptureDraftNotifier([this._initial = const CaptureDraft()]);

  final CaptureDraft _initial;

  @override
  CaptureDraft build() => _initial;

  void photoTaken(String path) => state = state.copyWith(photoPath: path);
  void species(String id) => state = state.copyWith(speciesId: id);
  void name(String value) => state = state.copyWith(name: value);
  void characteristics(String value) =>
      state = state.copyWith(characteristics: value);
  void health(HealthObservation value) => state = state.copyWith(health: value);

  /// Clears the draft. Called after publishing and after discarding, so a
  /// second capture never inherits the first one's answers.
  void reset() => state = const CaptureDraft();
}

final captureDraftProvider =
    NotifierProvider<CaptureDraftNotifier, CaptureDraft>(
      CaptureDraftNotifier.new,
    );
