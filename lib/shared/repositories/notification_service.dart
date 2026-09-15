import '../models/spotly_notification.dart';

abstract interface class NotificationService {
  /// Asks for permission to post notifications, returning whether it was
  /// granted. Android 13+ requires this; earlier versions grant it implicitly.
  Future<bool> ensurePermission();

  /// Posts [notification], replacing any earlier one with the same id.
  ///
  /// **Never throws.** A notification that fails is not worth failing the
  /// action that produced it — the same contract Phase 5's place lookup and
  /// Phase 6's share render carry.
  Future<void> show(SpotlyNotification notification);
}
