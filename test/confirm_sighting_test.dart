import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/features/progress/progress_providers.dart';

import 'fakes/fake_progress_repository.dart';
import 'package:spotly/shared/widgets/spotly_button.dart';
import 'package:spotly/core/database/app_database.dart';
import 'package:spotly/core/database/drift_animal_repository.dart';
import 'package:spotly/core/database/seed_data.dart';
import 'package:spotly/features/animal/animal_card_screen.dart';
import 'package:spotly/features/animal/widgets/confirm_sighting_sheet.dart';
import 'package:spotly/features/auth/auth_providers.dart';
import 'package:spotly/features/explore/explore_providers.dart';
import 'package:spotly/shared/models/geo_point.dart';
import 'package:spotly/shared/models/health_observation.dart';
import 'package:spotly/shared/models/sighting.dart';
import 'package:spotly/shared/models/spotly_user.dart';

import 'fakes/fake_auth_repository.dart';
import 'fakes/fake_location_service.dart';

const _here = GeoPoint(lat: 12.97, lng: 77.59);

/// Roughly what the emulator took to answer with no GPS fix.
const _slowFix = Duration(seconds: 30);

/// Lets the fake's pending timer fire, so it does not outlive the test --
/// flutter_test fails a test that leaves timers behind.
Future<void> _drainSlowFix(WidgetTester tester) =>
    tester.pump(_slowFix + const Duration(seconds: 1));

/// The real constructors, read from `test/fakes/`:
/// `FakeAuthRepository({SpotlyUser? initialUser, SpotlyUser? signInResult})`
/// and `FakeLocationService({required bool granted, GeoPoint? position})`.
Widget _app(
  AppDatabase db, {
  Duration locationDelay = Duration.zero,
  FakeProgressRepository? progress0,
}) {
  final progress = progress0 ?? FakeProgressRepository();
  return ProviderScope(
      overrides: [
        animalRepositoryProvider.overrideWithValue(DriftAnimalRepository(db)),
        progressRepositoryProvider.overrideWithValue(progress),
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(
            initialUser: SpotlyUser(
              id: 'u1',
              displayName: 'Krishna',
              createdAt: DateTime(2026, 8, 1),
            ),
          ),
        ),
        locationServiceProvider.overrideWithValue(
          FakeLocationService(
            granted: true,
            position: _here,
            delay: locationDelay,
          ),
        ),
      ],
      child: const MaterialApp(home: AnimalCardScreen(animalId: 'a1')),
  );
}

/// A seeded in-memory database, closed when the test ends.
///
/// Seeded deliberately: `a1` arrives with Task 2's backfilled journey, so a
/// confirmation is exercised against an animal that already has a history.
Future<AppDatabase> _db() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await seedIfEmpty(db);
  addTearDown(db.close);
  return db;
}

Future<void> _openSheet(WidgetTester tester) async {
  final button = find.textContaining('I found');
  // scrollUntilVisible only guarantees the widget is *built*. It can still sit
  // past the bottom edge, and a tap on an off-viewport widget hit-tests
  // nothing and silently does not open the sheet. ensureVisible finishes the
  // job.
  await tester.scrollUntilVisible(
    button,
    200,
    scrollable: find.byType(Scrollable),
  );
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  test('a confirmation lands in the journey and moves the counts', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    final repo = DriftAnimalRepository(db);

    final before = await repo.profile('a1');
    await repo.confirmSighting(
      Sighting(
        id: 'sig-test-1',
        animalId: 'a1',
        userId: 'u1',
        photoPath: null,
        location: _here,
        health: HealthObservation.injured,
        note: null,
        observedAt: DateTime(2026, 9, 5),
      ),
    );
    final after = await repo.profile('a1');

    expect(after!.sightingCount, before!.sightingCount + 1);
    expect(
      after.observations[HealthObservation.injured],
      before.observations[HealthObservation.injured]! + 1,
    );
    expect(after.journey.last.sighting.id, 'sig-test-1');

    await db.close();
  });

  test('confirming updates the animal last-seen date', () async {
    // Otherwise the map's "last seen" and the card's journey disagree, which is
    // the same class of bug as the sightings count was.
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await seedIfEmpty(db);
    final repo = DriftAnimalRepository(db);

    final at = DateTime(2026, 9, 5);
    await repo.confirmSighting(
      Sighting(
        id: 'sig-test-2',
        animalId: 'a1',
        userId: 'u1',
        photoPath: null,
        location: _here,
        health: HealthObservation.healthy,
        note: null,
        observedAt: at,
      ),
    );

    expect((await repo.byId('a1'))!.lastSeenAt, at);
    await db.close();
  });

  testWidgets('the card offers to confirm, and asks before writing', (
    tester,
  ) async {
    final db = await _db();
    await tester.pumpWidget(_app(db));
    await tester.pumpAndSettle();

    final repo = DriftAnimalRepository(db);
    final before = (await repo.profile('a1'))!.journey.length;

    await _openSheet(tester);

    // The sheet asks first. Nothing is written yet.
    expect(find.textContaining('Is this'), findsOneWidget);
    expect((await repo.profile('a1'))!.journey.length, before);
  });

  testWidgets('an observation is required before confirming', (tester) async {
    final db = await _db();
    await tester.pumpWidget(_app(db));
    await tester.pumpAndSettle();

    await _openSheet(tester);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();

    // Yes, but no observation picked: the confirm button stays disabled.
    final button = tester.widget<SpotlyButton>(
      find.widgetWithText(SpotlyButton, 'Confirm sighting'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('confirming updates the card without a restart', (tester) async {
    final db = await _db();
    await tester.pumpWidget(_app(db));
    await tester.pumpAndSettle();

    final repo = DriftAnimalRepository(db);
    final before = (await repo.profile('a1'))!.journey.length;

    await _openSheet(tester);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();

    // Scoped to the chip: the journey behind the sheet renders the same label
    // under every seeded sighting, so a bare find.text is ambiguous.
    await tester.tap(
      find.widgetWithText(ChoiceChip, HealthObservation.healthy.label),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm sighting'));
    await tester.pumpAndSettle();

    expect((await repo.profile('a1'))!.journey.length, before + 1);

    // Definition of done item 8: the card itself, not only the database.
    await tester.scrollUntilVisible(
      find.text('Sightings'),
      -200,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('${before + 1}'), findsWidgets);
  });

  testWidgets('the disclaimer is shown where the observation is recorded', (
    tester,
  ) async {
    // Section 14 applies at the point of recording, not only where health is
    // displayed. Phase 3's capture screen follows the same rule.
    final db = await _db();
    await tester.pumpWidget(_app(db));
    await tester.pumpAndSettle();

    await _openSheet(tester);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();

    // Scoped to the sheet: the observation bars on the card behind it carry
    // the same text, and both being present is correct.
    expect(
      find.descendant(
        of: find.byType(ConfirmSightingSheet),
        matching: find.text(HealthObservation.disclaimer),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a slow location fix does not hold the confirmation hostage', (
    tester,
  ) async {
    // Found on device, not here: with no GPS fix the emulator took over
    // thirty seconds to answer, and the sheet sat on a spinner throughout.
    // The old `?? defaultCentre` only ever caught a null -- never a call that
    // had simply not returned. The spec's own words are that a confirmation
    // should take five seconds.
    final db = await _db();
    await tester.pumpWidget(_app(db, locationDelay: _slowFix));
    await tester.pumpAndSettle();

    final repo = DriftAnimalRepository(db);
    final before = (await repo.profile('a1'))!.journey.length;

    await _openSheet(tester);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(ChoiceChip, HealthObservation.healthy.label),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm sighting'));

    // Advance past the 4s timeout and no further. `pumpAndSettle` cannot be
    // used here: it keeps pumping frames and advancing the fake clock, sails
    // past the 30s fix, and the test then passes with the timeout removed --
    // which is exactly what it is meant to catch. Caught by mutation.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();

    expect((await repo.profile('a1'))!.journey.length, before + 1);
    await _drainSlowFix(tester);
  });

  testWidgets('with no fix, the sighting reuses the animal own point', (
    tester,
  ) async {
    // Falling back to the city centre would drop the confirmation kilometres
    // from the animal. Re-fuzzing the animal's approximate point would walk it
    // a further 150m on every confirmation. Reusing it as-is does neither.
    final db = await _db();
    await tester.pumpWidget(_app(db, locationDelay: _slowFix));
    await tester.pumpAndSettle();

    final repo = DriftAnimalRepository(db);
    final animal = (await repo.byId('a1'))!;

    await _openSheet(tester);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(ChoiceChip, HealthObservation.healthy.label),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm sighting'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();

    final written = (await repo.profile('a1'))!.journey.last.sighting;
    expect(written.location.lat, closeTo(animal.approxLocation.lat, 1e-9));
    expect(written.location.lng, closeTo(animal.approxLocation.lng, 1e-9));
    await _drainSlowFix(tester);
  });

  testWidgets('confirming awards XP for the sighting that was written', (
    tester,
  ) async {
    // The award is a separate call from the write, so nothing in the type
    // system ties them together: reordering the save, or an early return,
    // silently stops XP being paid while every other test stays green.
    //
    // It asserts the ID too. The sighting id used to be generated twice --
    // once for the row, once for the ledger -- which filed the XP under a
    // sighting that did not exist and made the award impossible to undo.
    final db = await _db();
    final progress = FakeProgressRepository();
    await tester.pumpWidget(_app(db, progress0: progress));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('I found').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Healthy').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Save').first);
    await tester.pumpAndSettle();

    expect(progress.confirmations, hasLength(1));
    expect(progress.confirmations.single.animalId, 'a1');
    expect(progress.confirmations.single.userId, 'u1');

    final written = await db.select(db.sightings).get();
    expect(
      written.map((s) => s.id),
      contains(progress.confirmations.single.sightingId),
      reason: 'the XP must be filed under a sighting that really exists',
    );
  });
}
