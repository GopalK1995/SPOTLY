/// Where a photo lives on the server, derived rather than stored.
///
/// The local database keeps the DEVICE path — `/data/.../photos/x.jpg` — which
/// is what renders the photo on this phone and is meaningless anywhere else.
/// The outbox payload carries the STORAGE path instead. Keeping both in one
/// column would mean the app could not tell which kind it was holding, and the
/// answer would differ per row depending on whether it had ever synced.
///
/// Derived from ids, so it needs no lookup and no second round trip: the path
/// is knowable at enqueue time, which is what lets the row and its photo be
/// queued together and uploaded independently.
abstract final class PhotoPath {
  static const bucket = 'animal-photos';

  /// The photo a sighting carries.
  ///
  /// Keyed by sighting, not by animal: an animal accumulates a photo per
  /// confirmation, and keying by animal would make every new sighting
  /// overwrite the discovery photo.
  static String forSighting(String animalId, String sightingId) =>
      'animals/$animalId/$sightingId.jpg';

  /// Whether [path] is a server path rather than a device one.
  ///
  /// Device paths are absolute; storage paths are relative to the bucket. The
  /// distinction matters on pull, where a row arriving from the server must
  /// not be treated as something openable with dart:io.
  static bool isRemote(String path) =>
      path.startsWith('animals/') && !path.startsWith('/');
}
