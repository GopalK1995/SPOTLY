import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/repositories/geofence_service.dart';
import '../../shared/repositories/notification_prefs.dart';
import '../../shared/repositories/notification_service.dart';

/// Overridden in `main()`, exactly as the database and auth providers are.
///
/// Throwing rather than defaulting to a no-op: a silent no-op implementation
/// would make "notifications do nothing" look like correct behaviour in every
/// test that forgot to override it.
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final notificationPrefsProvider = Provider<NotificationPrefs>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

final geofenceServiceProvider = Provider<GeofenceService>(
  (ref) => throw UnimplementedError('overridden in main()'),
);
