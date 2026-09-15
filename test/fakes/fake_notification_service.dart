import 'package:spotly/shared/models/spotly_notification.dart';
import 'package:spotly/shared/repositories/notification_service.dart';

/// Records what would have been posted.
class FakeNotificationService implements NotificationService {
  final shown = <SpotlyNotification>[];

  /// What [ensurePermission] answers. False is the interesting case: the app
  /// must keep working when someone declines.
  bool granted;

  /// How many times permission was asked for, so a test can prove the app
  /// does not re-prompt on every launch.
  int permissionAsks = 0;

  FakeNotificationService({this.granted = true});

  @override
  Future<bool> ensurePermission() async {
    permissionAsks++;
    return granted;
  }

  @override
  Future<void> show(SpotlyNotification notification) async =>
      shown.add(notification);

  /// The titles posted, in order. Reads better than digging into the objects
  /// in an expectation.
  List<String> get titles => [for (final n in shown) n.title];
}
