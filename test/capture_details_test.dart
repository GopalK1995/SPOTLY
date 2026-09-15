import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/widgets/spotly_button.dart';
import 'package:spotly/features/capture/capture_draft.dart';
import 'package:spotly/features/capture/capture_providers.dart';
import 'package:spotly/features/capture/screens/capture_details_screen.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/rarity_tier.dart';
import 'package:spotly/shared/models/species.dart';

import 'fakes/fake_animal_repository.dart';

const _species = [
  Species(
    id: 's1',
    name: 'Street Dog',
    category: 'Mammal',
    rarity: RarityTier.common,
    icon: 'dog',
  ),
  Species(
    id: 's8',
    name: 'Slender Loris',
    category: 'Mammal',
    rarity: RarityTier.legendary,
    icon: 'loris',
  ),
];

Widget _screen() => ProviderScope(
  overrides: [
    animalRepositoryProvider.overrideWithValue(
      FakeAnimalRepository(species: _species),
    ),
    captureDraftProvider.overrideWith(
      () =>
          CaptureDraftNotifier(const CaptureDraft(photoPath: '/tmp/shot.jpg')),
    ),
  ],
  child: const MaterialApp(home: CaptureDetailsScreen()),
);

/// The form is a ListView, which only builds visible children. On the default
/// 800x600 test surface the observation picker and Continue button sit below
/// the fold and simply do not exist in the widget tree, so `find.text` returns
/// nothing and every assertion fails for a reason unrelated to the code.
///
/// A tall surface lays the whole form out at once. These tests are about the
/// form's *rules* — what is required, what the disclaimer says — not about how
/// it behaves on a short screen; that is what `capture_layout_test.dart`
/// covers, at a real phone size.
void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

SpotlyButton _continueButton(WidgetTester tester) =>
    tester.widget<SpotlyButton>(find.widgetWithText(SpotlyButton, 'Continue'));

void main() {
  testWidgets('the §14 disclaimer is on screen with the observation picker', (
    tester,
  ) async {
    // PRD §14 requires this wording. It exists for an ethical reason, so it is
    // asserted rather than left as markup a refactor can quietly drop.
    _useTallSurface(tester);
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    expect(find.text(HealthObservation.disclaimer), findsOneWidget);
  });

  testWidgets('every §14 observation state is offered', (tester) async {
    _useTallSurface(tester);
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    for (final o in HealthObservation.values) {
      expect(find.text(o.label), findsOneWidget, reason: 'missing ${o.name}');
    }
  });

  testWidgets(
    'Continue is blocked until species, name and observation are set',
    (tester) async {
      _useTallSurface(tester);
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();

      expect(
        _continueButton(tester).onPressed,
        isNull,
        reason: 'nothing chosen yet',
      );
    },
  );

  testWidgets('filling the required fields enables Continue', (tester) async {
    _useTallSurface(tester);
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Street Dog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Bruno');
    await tester.tap(find.text('Looks healthy'));
    await tester.pumpAndSettle();

    expect(_continueButton(tester).onPressed, isNotNull);
  });

  testWidgets('"Not sure" satisfies the observation requirement', (
    tester,
  ) async {
    // Observation is required, but must never be a wall: someone who cannot
    // tell must still be able to log the animal.
    _useTallSurface(tester);
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Street Dog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Bruno');
    await tester.tap(find.text('Not sure'));
    await tester.pumpAndSettle();

    expect(_continueButton(tester).onPressed, isNotNull);
  });

  testWidgets('a name of only whitespace does not count', (tester) async {
    _useTallSurface(tester);
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Street Dog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.tap(find.text('Looks healthy'));
    await tester.pumpAndSettle();

    expect(_continueButton(tester).onPressed, isNull);
  });

  testWidgets('characteristics are optional', (tester) async {
    _useTallSurface(tester);
    await tester.pumpWidget(_screen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Street Dog'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Bruno');
    await tester.tap(find.text('Looks healthy'));
    await tester.pumpAndSettle();

    // Nothing typed into the characteristics field, and Continue still works.
    expect(_continueButton(tester).onPressed, isNotNull);
  });
}
