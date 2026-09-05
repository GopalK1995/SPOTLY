import 'dart:async';

import 'package:flutter/foundation.dart';

/// Adapts a [Stream] to the [Listenable] that `GoRouter.refreshListenable`
/// expects, so the router re-evaluates its redirect on every auth change.
class GoRouterRefreshStream extends ChangeNotifier {
  late final StreamSubscription<dynamic> _sub;

  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
