import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal_profile.dart';

/// PRD §23's card as plain text.
///
/// Sent alongside the image so a recipient with images off still gets
/// something, and used alone when the render fails.
///
/// **Contains no coordinate.** The locality — "Bengaluru" — is the finest
/// location Spotly will export, and it is already an approximation of an
/// approximation. §22 forbids anything that could identify where someone
/// lives, and this is the only artefact that leaves the device.
String shareTextFor(AnimalProfile profile) {
  final discoverer = profile.firstDiscoverer;
  final place = profile.animal.discoveryPlace?.trim();
  final n = profile.sightingCount;

  return [
    'SPOTLY',
    profile.animal.name.toUpperCase(),
    if (discoverer != null) 'Discovered by $discoverer',
    // Omitted rather than printed empty: an animal captured offline has no
    // place, and a lone pin emoji looks like a bug.
    if (place != null && place.isNotEmpty) '📍 $place',
    '$n ${n == 1 ? 'sighting' : 'sightings'}',
    'Discover life around you.',
  ].join('\n');
}

/// §23's share card, drawn in the app's own palette and type.
///
/// Rendered offscreen to a PNG, so it has a fixed size and is never laid out
/// by a real screen.
///
/// **Never put `approxLocation` in this widget, in any form.** A `Text` holding
/// a latitude would be baked into the image, and the image is the one thing
/// Spotly makes that travels.
class ShareCard extends StatelessWidget {
  final AnimalProfile profile;

  /// An **already resolved** photo, or null to draw the paw fallback.
  ///
  /// Not a path: `Image.asset` and `Image.file` resolve asynchronously, and
  /// this card is painted in a single offscreen frame. An unresolved image
  /// draws neither the photo nor its `errorBuilder`, and the card came out
  /// with an empty ring — found by looking at a rendered PNG, which no test
  /// had caught. The caller resolves first and passes the outcome.
  final ImageProvider? photo;

  const ShareCard({super.key, required this.profile, this.photo});

  static const width = 600.0;
  static const height = 800.0;

  @override
  Widget build(BuildContext context) {
    final tier = profile.species?.rarity;
    final colour = tier == null ? AppColors.primary : AppColors.rarity(tier);
    final discoverer = profile.firstDiscoverer;
    final place = profile.animal.discoveryPlace?.trim();
    final n = profile.sightingCount;

    return SizedBox(
      width: width,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colour.withValues(alpha: 0.22), AppColors.surface],
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 56),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'SPOTLY',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 22,
                letterSpacing: 4,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 44),
            // The animal's photo, not §23's emoji. `Species.icon` holds
            // 'dog' — a name, not an emoji — and inventing a name-to-emoji map
            // to satisfy a mockup would be a second source of truth for how a
            // species looks.
            Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: colour, width: 6),
              ),
              child: ClipOval(
                child: photo == null
                    ? ColoredBox(
                        color: colour.withValues(alpha: 0.18),
                        child: Icon(Icons.pets, color: colour, size: 96),
                      )
                    : Image(image: photo!, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 32),
            Text(
              profile.animal.name.toUpperCase(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 44,
                letterSpacing: 1,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 14),
            if (discoverer != null)
              Text(
                'Discovered by $discoverer',
                style: TextStyle(
                  fontSize: 20,
                  color: AppColors.ink.withValues(alpha: 0.7),
                ),
              ),
            if (place != null && place.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '📍 $place',
                style: TextStyle(
                  fontSize: 20,
                  color: AppColors.ink.withValues(alpha: 0.7),
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              '$n ${n == 1 ? 'sighting' : 'sightings'}',
              style: TextStyle(
                fontSize: 20,
                color: AppColors.ink.withValues(alpha: 0.7),
              ),
            ),
            const Spacer(),
            Text(
              'Discover life around you.',
              style: TextStyle(
                fontSize: 18,
                color: AppColors.ink.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
