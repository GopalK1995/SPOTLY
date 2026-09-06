import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/repositories/notification_prefs.dart';
import 'notification_providers.dart';

/// What each channel is called and what it promises.
///
/// Beside the enum rather than inside it: the enum is a shared contract with
/// no business knowing how a screen words things.
const _labels = {
  NotificationChannel.milestones: (
    'Badge milestones',
    'When you earn a badge.',
  ),
  NotificationChannel.nearby: (
    'Nearby animals',
    "When you are near an animal a friend found and you have not confirmed.",
  ),
  NotificationChannel.friendDiscovery: (
    'Friend discoveries',
    'When a friend finds something new.',
  ),
  NotificationChannel.confirmation: (
    'Confirmations',
    'When someone confirms an animal you found.',
  ),
};

/// The four switches, and the permissions two of them actually need.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  /// Read once into local state rather than watched.
  ///
  /// A switch has to move the instant it is tapped; waiting for a re-read of
  /// `shared_preferences` makes it visibly lag the finger.
  Map<NotificationChannel, bool>? _values;

  /// Guards against a second tap while a permission dialog is open, which
  /// would stack two system prompts.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = ref.read(notificationPrefsProvider);
    final values = <NotificationChannel, bool>{
      for (final c in NotificationChannel.values) c: await prefs.isEnabled(c),
    };
    if (mounted) setState(() => _values = values);
  }

  Future<void> _set(NotificationChannel channel, bool on) async {
    if (_busy) return;
    _busy = true;
    try {
      if (channel == NotificationChannel.nearby && on) {
        await _enableNearby();
        return;
      }

      await ref.read(notificationPrefsProvider).setEnabled(channel, on);
      if (mounted) setState(() => _values![channel] = on);

      if (channel == NotificationChannel.nearby && !on) {
        // Clearing is the whole promise of the off switch: a fence left
        // registered would keep watching a place the user just declined.
        await ref.read(geofenceServiceProvider).clear();
      }
    } finally {
      _busy = false;
    }
  }

  /// Turns nearby on only if BOTH permissions are granted.
  ///
  /// A switch that reads "on" while silently never firing is worse than one
  /// that reads "off": the user stops expecting the feature to work and has
  /// no idea why.
  Future<void> _enableNearby() async {
    final canNotify = await ref
        .read(notificationServiceProvider)
        .ensurePermission();
    if (!canNotify) {
      _refuse('Nearby alerts needs notification permission to reach you.');
      return;
    }

    final canLocate = await ref
        .read(geofenceServiceProvider)
        .requestPermission();
    if (!canLocate) {
      // Names what is missing rather than saying "failed". Android grants
      // "while using the app" far more readily than "all the time", and the
      // difference is the whole feature.
      _refuse(
        'Nearby alerts needs location access set to "Allow all the time".',
      );
      return;
    }

    await ref
        .read(notificationPrefsProvider)
        .setEnabled(NotificationChannel.nearby, true);
    if (mounted) {
      setState(() => _values![NotificationChannel.nearby] = true);
    }

    // The preference alone monitors nothing. Without this the switch reads
    // "on", both permissions are granted, and no fence is ever registered --
    // a feature that is fully wired everywhere except at the point of use.
    await refreshNearbyFences(ref);
  }

  void _refuse(String message) {
    if (!mounted) return;
    // The switch never moved, because it renders from `_values` and nothing
    // was written. Saying why is the only thing left to do.
    setState(() => _values![NotificationChannel.nearby] = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final values = _values;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        elevation: 0,
        title: const Text('Notifications'),
      ),
      body: SafeArea(
        child: values == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 32),
                children: [
                  for (final channel in NotificationChannel.values)
                    SwitchListTile(
                      value: values[channel]!,
                      // Null disables the tile outright. A channel with
                      // nothing to fire on should not pretend to be a choice.
                      onChanged: channel.available
                          ? (on) => _set(channel, on)
                          : null,
                      title: Text(
                        _labels[channel]!.$1,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        channel.available
                            ? _labels[channel]!.$2
                            : 'Arrives with sync.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                        ),
                      ),
                      activeThumbColor: AppColors.onPrimary,
                      activeTrackColor: AppColors.primary,
                    ),
                ],
              ),
      ),
    );
  }
}
