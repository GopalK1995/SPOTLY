import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/explore/widgets/animal_marker.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/core/theme/app_colors.dart';

void main() {
  testWidgets('marker paints the rarity ring and responds to tap', (
    tester,
  ) async {
    var tapped = false;
    final animal = Animal(
      id: 'a1',
      name: 'Bruno',
      speciesId: 's1',
      approxLocation: const GeoPoint(lat: 12.9, lng: 77.6),
      photoUrl: 'assets/mock/dog.jpg',
      sightingCount: 2,
      lastSeenAt: DateTime(2026),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnimalMarker(
              animal: animal,
              tier: RarityTier.legendary,
              onTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    // Let the bounce-in animation settle so the ring is at full scale.
    await tester.pumpAndSettle();

    await tester.tap(find.byType(AnimalMarker));
    expect(tapped, isTrue);

    // The ring container must be decorated with the legendary rarity colour.
    final container = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(AnimalMarker),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).border != null,
            ),
          )
          .first,
    );
    final decoration = container.decoration as BoxDecoration;
    final border = decoration.border as Border;
    expect(border.top.color, AppColors.rarity(RarityTier.legendary));
    expect(border.top.width, 4);
  });
}
