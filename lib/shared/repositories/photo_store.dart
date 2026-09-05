/// Where captured photos live on the device. Pure Dart, zero package imports.
///
/// Feature code depends on this; `FilePhotoStore` in `lib/core/camera/` is the
/// only implementation, and the only place `flutter_image_compress` appears.
abstract interface class PhotoStore {
  /// Compresses [tempPath] and stores it permanently under [id].
  /// Returns the stored file's path, which becomes `Animal.photoUrl`.
  Future<String> save(String tempPath, String id);

  /// Deletes a photo. Safe to call when the file is already gone.
  Future<void> discard(String path);
}
