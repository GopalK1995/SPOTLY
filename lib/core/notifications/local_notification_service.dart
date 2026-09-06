import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../shared/models/spotly_notification.dart';
import '../../shared/repositories/notification_service.dart';

/// The one channel Spotly posts on, created before the first notification.
///
/// Android silently drops a post to a channel that does not exist, with no
/// error anywhere — so this is created in [LocalNotificationService.init]
/// rather than lazily at first use.
const _channel = AndroidNotificationChannel(
  'spotly_main',
  'Spotly',
  description: 'Your milestones, and friends\' animals you are near.',
  importance: Importance.defaultImportance,
);

/// Maps a [SpotlyNotification.id] onto the `int` Android requires.
///
/// FNV-1a, not `String.hashCode`. Dart's string hash is deterministic within
/// one process but explicitly not guaranteed across runs, and this id is the
/// whole mechanism by which re-showing a notification REPLACES the previous
/// one instead of stacking a second copy. An id that changes when the app
/// restarts would show "You earned First Spot!" twice, which is precisely the
/// over-notifying §21 rules out.
///
/// Masked to 31 bits: Android notification ids are a signed 32-bit int, and a
/// negative id is legal but needlessly surprising in logs.
@visibleForTesting
int stableNotificationId(String id) {
  var hash = 0x811c9dc5;
  for (final unit in id.codeUnits) {
    hash = (hash ^ unit) * 0x01000193;
    hash &= 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}

/// Posts notifications through `flutter_local_notifications`.
///
/// Takes an [onRoute] callback rather than the router itself, so `core/` never
/// learns that go_router exists.
class LocalNotificationService implements NotificationService {
  final FlutterLocalNotificationsPlugin _plugin;

  /// Public so it can be an initializing formal: Dart forbids a named
  /// parameter starting with an underscore, so a private field here would
  /// force the assignment form the analyzer flags.
  final void Function(String route) onRoute;

  LocalNotificationService({
    required this.onRoute,
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Wires up the tap callback and creates the channel.
  ///
  /// Never throws: a device that refuses to initialise notifications is a
  /// device that gets no notifications, not one that fails to start.
  Future<void> init() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          // The launcher icon. A missing icon makes Android drop the post.
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: (response) {
          final route = response.payload;
          if (route != null && route.isNotEmpty) onRoute(route);
        },
      );
      await _android?.createNotificationChannel(_channel);
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> ensurePermission() async {
    try {
      // Null means "not applicable", which on Android 12 and below is a grant:
      // the permission did not exist before 13. Treating null as a refusal
      // would silence the app on every older device.
      return await _android?.requestNotificationsPermission() ?? true;
    } catch (e) {
      debugPrint('Notification permission unavailable: $e');
      return false;
    }
  }

  @override
  Future<void> show(SpotlyNotification notification) async {
    try {
      await _plugin.show(
        id: stableNotificationId(notification.id),
        title: notification.title,
        body: notification.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'spotly_main',
            'Spotly',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        payload: notification.route,
      );
    } catch (e) {
      // Swallowed on purpose. See NotificationService.show's contract: the
      // badge is still earned whether or not the phone managed to say so.
      debugPrint('Could not show notification ${notification.id}: $e');
    }
  }
}
