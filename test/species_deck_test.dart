import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:spotly/features/discoveries/widgets/species_shelf.dart';
import 'package:spotly/shared/models/animal.dart';
import 'package:spotly/shared/models/collection_summary.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';

Animal _animal(String id, String name) => Animal(
  id: id,
  name: name,
  speciesId: 's1',
  photoUrl: 'assets/mock/dog.jpg',
  approxLocation: const GeoPoint(lat: 12.97, lng: 77.59),
  sightingCount: 1,
  lastSeenAt: DateTime(2026, 9, 1),
);

const _streetDog = Species(
  id: 's1',
  name: 'Street Dog',
  category: 'Mammal',
  rarity: RarityTier.common,
  icon: 'dog',
);

late String? tapped;

Widget _app(List<Animal> animals) {
  tapped = null;
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: SpeciesShelf(
            shelf: Shelf(name: 'Dog', animals: animals),
            species: const {'s1': _streetDog},
          ),
        ),
      ),
      GoRoute(
        path: '/animal/:id',
        builder: (_, state) {
          tapped = state.pathParameters['id'];
          return const Scaffold(body: Text('card'));
        },
      ),
    ],
  );
  return MaterialApp.router(routerConfig: router);
}

void main() {
  testWidgets('cards overlap, which is what makes a deck look thick', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app([_animal('a1', 'Bruno'), _animal('a2', 'Moti')]),
    );
    await tester.pumpAndSettle();

    final cards = find.byType(GestureDetector);
    final first = tester.getTopLeft(cards.at(0));
    final second = tester.getTopLeft(cards.at(1));

    final gap = second.dx - first.dx;
    expect(gap, SpeciesShelf.step);
    expect(
      gap,
      lessThan(SpeciesShelf.cardWidth),
      reason: 'a gap at least as wide as a card is a row, not a deck',
    );
  });

  testWidgets('the card you can see is the card you tap', (tester) async {
    // In the overlap, two cards occupy the same pixels. The one drawn on top
    // is the one whose photo is visible, so it has to be the one that takes
    // the tap -- otherwise tapping a face opens a different animal, which is
    // the kind of bug that reads as the app being possessed.
    await tester.pumpWidget(
      _app([_animal('a1', 'Bruno'), _animal('a2', 'Moti')]),
    );
    await tester.pumpAndSettle();

    // A point inside the second card, within the region it overlaps the first.
    final second = tester.getTopLeft(find.byType(GestureDetector).at(1));
    await tester.tapAt(second + const Offset(6, 60));
    await tester.pumpAndSettle();

    expect(tapped, 'a2');
  });

  testWidgets('a single animal still renders a full card', (tester) async {
    // The width arithmetic is (n - 1) * step + cardWidth, which is the kind
    // of expression that goes negative at n = 1 if it is wrong.
    await tester.pumpWidget(_app([_animal('a1', 'Bruno')]));
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byType(GestureDetector).first).width,
      SpeciesShelf.cardWidth,
    );
    expect(find.text('Bruno'), findsOneWidget);
    expect(find.text('1 animal'), findsOneWidget);
  });

  testWidgets('the deck is wide enough for its whole last card', (
    tester,
  ) async {
    // The last card is the only one that needs its full width; every earlier
    // one is covered down to `step`. Get the arithmetic wrong and the last
    // card is CLIPPED, not moved -- so a test comparing card positions sees
    // nothing at all, which is how the first version of this file passed
    // against `width: n * step`.
    const n = 5;
    await tester.pumpWidget(
      _app([for (var i = 1; i <= n; i++) _animal('a$i', 'Animal $i')]),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(SpeciesShelf.contentKey)).width,
      (n - 1) * SpeciesShelf.step + SpeciesShelf.cardWidth,
    );
  });

  testWidgets('the deck scrolls rather than overflowing', (tester) async {
    // Twelve cards is wider than any phone. If this laid out in a plain Row
    // the test would report an overflow and the real app would paint a
    // yellow-and-black stripe over the shelf.
    await tester.pumpWidget(
      _app([for (var i = 1; i <= 12; i++) _animal('a$i', 'Animal $i')]),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
  });
}
