import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/animal_profile.dart';
import '../../shared/repositories/share_service.dart';

/// Overridden in `main()`. Interface only here — no vendor imports in feature
/// code.
final shareServiceProvider = Provider<ShareService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// Draws the share card offscreen and returns a PNG path, or null.
///
/// A provider so a test can substitute one that returns null. A test that
/// depends on a real offscreen render *genuinely* failing passes for the wrong
/// reason the next time Flutter changes, and there is no reliable way to force
/// that failure anyway.
typedef ShareCardRenderer = Future<String?> Function(
  AnimalProfile profile, {
  ImageProvider? photo,
});

final shareCardRendererProvider = Provider<ShareCardRenderer>(
  (ref) => throw UnimplementedError('overridden in main()'),
);
