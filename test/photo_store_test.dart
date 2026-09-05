import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/core/camera/photo_store.dart';

// Only `discard` is unit-tested here, and it touches the filesystem directly
// without `getApplicationDocumentsDirectory`. Mocking path_provider would mean
// importing path_provider_platform_interface, which is a *transitive*
// dependency — importing it directly trips depend_on_referenced_packages, the
// same lint that bit the profile screen in Phase 1.
//
// Compression is not unit-tested either: flutter_image_compress is a native
// plugin with no Dart fallback, so a test would only assert that a method
// channel was called. It is verified for real in Task 6 by checking the
// stored file's size on device.
void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spotly_photo_test');
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('discard removes the file', () async {
    final f = File('${tmp.path}/temp.jpg')..writeAsBytesSync([1, 2, 3]);
    await const FilePhotoStore().discard(f.path);
    expect(f.existsSync(), isFalse);
  });

  test('discarding a file that is already gone does not throw', () async {
    // Abandoning a capture twice, or after the OS cleared its temp directory,
    // must not crash the app on the way out.
    await expectLater(
      const FilePhotoStore().discard('${tmp.path}/never_existed.jpg'),
      completes,
    );
  });
}
