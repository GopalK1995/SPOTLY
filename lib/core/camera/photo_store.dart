import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

import '../../shared/repositories/photo_store.dart';

/// Stores photos in the app's documents directory, compressed.
///
/// PRD §26 says compress before upload — but upload is Phase 8, and an
/// uncompressed 12MP photo is around 4 MB. Thirty discoveries would be ~120 MB
/// of device storage for a feature that has not shipped. So compression
/// happens at capture and the original is never kept.
class FilePhotoStore implements PhotoStore {
  const FilePhotoStore();

  /// Long edge in pixels. Enough to identify an animal, roughly a tenth the
  /// size of the original.
  static const maxDimension = 1600;
  static const quality = 85;

  @override
  Future<String> save(String tempPath, String id) async {
    final documents = await getApplicationDocumentsDirectory();
    final dir = Directory('${documents.path}/photos');
    await dir.create(recursive: true);
    final target = '${dir.path}/$id.jpg';

    final result = await FlutterImageCompress.compressAndGetFile(
      tempPath,
      target,
      minWidth: maxDimension,
      minHeight: maxDimension,
      quality: quality,
    );

    if (result == null) {
      // Compression failed (unsupported format, out of space). Keep the photo
      // rather than lose the discovery — an animal that has wandered off is
      // not re-photographable.
      await File(tempPath).copy(target);
    }

    await discard(tempPath);
    return target;
  }

  @override
  Future<void> discard(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
