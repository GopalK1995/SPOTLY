import 'package:share_plus/share_plus.dart';

import '../../shared/repositories/share_service.dart';

/// The platform share sheet, via `share_plus`.
///
/// The only file in the app allowed to import it — feature code sees
/// [ShareService] and nothing else, enforced by `test/architecture_test.dart`.
class PlatformShareService implements ShareService {
  const PlatformShareService();

  @override
  Future<void> share({required String text, String? imagePath}) async {
    // share_plus 13's API: SharePlus.instance.share(ShareParams(...)). The
    // top-level `Share.share(text)` of earlier majors is deprecated — checked
    // against the installed package rather than assumed, after Phase 5 lost
    // time to a geocoding API that had moved.
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: imagePath == null ? null : [XFile(imagePath)],
      ),
    );
  }
}
