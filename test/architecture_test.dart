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
}
