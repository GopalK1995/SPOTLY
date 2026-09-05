// Regenerates assets/map/spotly_bright.json from OpenFreeMap's Bright style.
//
// Run:  dart run tool/build_map_style.dart
//
// Strips POI icon and label layers so the basemap reads as a backdrop for
// animal markers rather than a shop directory. Keeps roads, road labels,
// parks, water and buildings for orientation.
import 'dart:convert';
import 'dart:io';

const _source = 'https://tiles.openfreemap.org/styles/bright';
const _output = 'assets/map/spotly_bright.json';

/// Layer ids whose prefix marks them as POI decoration.
const _dropPrefixes = ['poi', 'place_of_worship', 'housenumber'];

Future<void> main() async {
  final client = HttpClient();
  final request = await client.getUrl(Uri.parse(_source));
  final response = await request.close();
  if (response.statusCode != 200) {
    stderr.writeln('Failed to fetch $_source: HTTP ${response.statusCode}');
    exit(1);
  }
  final style = jsonDecode(await response.transform(utf8.decoder).join())
      as Map<String, dynamic>;
  client.close();

  final layers = (style['layers'] as List).cast<Map<String, dynamic>>();
  final before = layers.length;

  style['layers'] = layers.where((l) {
    final id = (l['id'] as String? ?? '').toLowerCase();
    return !_dropPrefixes.any(id.startsWith);
  }).toList();

  final after = (style['layers'] as List).length;

  final file = File(_output);
  await file.parent.create(recursive: true);
  await file.writeAsString(const JsonEncoder.withIndent('  ').convert(style));

  stdout.writeln('Wrote $_output');
  stdout.writeln('Layers: $before -> $after (dropped ${before - after})');
}
