/// Hands something to the platform share sheet.
abstract interface class ShareService {
  /// Shares [text], with [imagePath] attached when one was rendered.
  ///
  /// A null [imagePath] is the ordinary degraded case, not an error: offscreen
  /// rendering fails on some devices, and a share that degrades beats a share
  /// that throws.
  Future<void> share({required String text, String? imagePath});
}
