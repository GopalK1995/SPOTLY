import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no feature file imports an infrastructure or vendor package', () {
    const banned = [
      'package:drift',
      'package:flutter_map',
      // Phase 5: place names are resolved in core/ and stored; feature code
      // reads a string, never the geocoder.
      'package:geocoding',
      'package:geolocator',
      // Phase 6: the share sheet lives behind ShareService in core/.
      'package:share_plus',
      // Phase 7: notifications and geofences live behind interfaces in core/.
      'package:flutter_local_notifications',
      'package:native_geofence',
      'package:supabase',
      'package:sqlite',
      'package:shared_preferences',
      'package:vector_map_tiles',
      'package:camera',
      'package:flutter_image_compress',
    ];
    final offenders = <String>[];

    final dir = Directory('lib/features');
    if (!dir.existsSync()) return;

    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final b in banned) {
        if (src.contains("import '$b") || src.contains('import "$b')) {
          offenders.add('${f.path} imports $b');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Feature code must depend only on models, interfaces and providers.',
    );
  });

  test('the style lock is enforced, not just written down', () {
    // Two rules from .tastemaker/style-lock.md that a grep can actually keep.
    //
    // The aliases are the interesting one. `background` and `ink` were the
    // light palette's names, kept pointing at the dark tokens so Phase 0-6
    // screens would compile during the migration. That scaffolding is exactly
    // what lets a screen go un-looked-at: it keeps rendering something
    // plausible while nobody checks whether the hierarchy still reads. They
    // are gone, and this stops them coming back one convenient import later.
    const forbidden = {
      'AppColors.background': 'the light-era alias; use bg or surface',
      'AppColors.ink': 'the light-era alias; use text or muted',
      'circular(999)': 'the lock allows 9/12/14/22 and nothing fully round',
    };

    final offenders = <String>[];
    for (final f in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) continue;
      final src = f.readAsStringSync();
      for (final entry in forbidden.entries) {
        if (src.contains(entry.key)) {
          offenders.add('${f.path}: ${entry.key} -- ${entry.value}');
        }
      }
    }
    expect(offenders, isEmpty);
  });

  test('screens use SpotlyButton, not the Material ones', () {
    // Phase 9 gave every button a lower lip that compresses under the thumb.
    // A FilledButton dropped in later would look almost right and feel
    // completely different, which is the worst of both.
    //
    // TextButton is deliberately allowed: dialog actions and inline links are
    // text buttons in Material and a 56px slab in an actions row is the wrong
    // control, not a missed one.
    //
    // Scoped to all of lib/, theme included. When this first ran it caught
    // app_theme.dart still styling FilledButton -- config for a widget the app
    // no longer builds, which can only drift out of step with the real
    // button. That is exactly the kind of thing this is for.
    const banned = ['FilledButton(', 'FilledButton.', 'ElevatedButton('];

    final offenders = <String>[];
    for (final f in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      for (final line in f.readAsLinesSync()) {
        final code = line.trim();
        // Comments mention these by name on purpose, explaining why they went.
        if (code.startsWith('//') || code.startsWith('///')) continue;
        for (final b in banned) {
          if (code.contains(b)) offenders.add('${f.path}: $code');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
