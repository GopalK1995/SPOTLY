import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/models/spotly_user.dart';
import '../auth/auth_providers.dart';
import '../discoveries/collection_providers.dart';
import '../discoveries/widgets/badge_wall.dart';
import '../discoveries/widgets/collection_stats.dart';
import '../sync/sync_controller.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// You, your totals, your badges, and the two settings pages.
///
/// Replaces the Phase 0 placeholder. This is also the first screen from which
/// `AuthRepository.signOut` is reachable: it was written in Phase 1 and called
/// by nothing until now.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authRepositoryProvider).currentUser;

    // `collectionSummaryProvider` is a family and cannot be watched without a
    // key, so the signed-out case is handled before the watch rather than
    // inside the provider — the same shape DiscoveriesScreen uses.
    if (me == null) {
      return const Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Sign in to see your profile.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            ),
          ),
        ),
      );
    }

    final summary = ref.watch(collectionSummaryProvider(me.id));
    final badges = ref.watch(badgesProvider(me.id));

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _Header(user: me),
            const SizedBox(height: 18),
            // The stats render as soon as they arrive rather than blocking
            // behind the badge query, which is the slower of the two.
            summary.when(
              loading: () => const _StatsPlaceholder(),
              error: (_, _) => const _StatsPlaceholder(),
              data: (s) => s == null
                  ? const _StatsPlaceholder()
                  : CollectionStats(
                      discovered: s.discovered,
                      speciesCollected: s.speciesCollected,
                      speciesTotal: s.speciesTotal,
                      areas: s.areasExplored,
                    ),
            ),
            if (badges.value?.isNotEmpty ?? false) ...[
              const SizedBox(height: 10),
              BadgeWall(badges: badges.value!),
            ],
            const SizedBox(height: 20),
            const _SyncRow(),
            _Row(
              icon: Icons.notifications_none_rounded,
              label: 'Notifications',
              onTap: () => context.push('/settings/notifications'),
            ),
            _Row(
              icon: Icons.lock_outline_rounded,
              label: 'Privacy',
              onTap: () => context.push('/settings/privacy'),
            ),
            _Row(
              icon: Icons.logout_rounded,
              label: 'Sign out',
              danger: true,
              onTap: () => _confirmSignOut(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  /// Asks first.
  ///
  /// Signing out is not destructive, but until Phase 8 syncs anything, every
  /// discovery on this phone exists only on this phone. That is alarming
  /// enough to be worth one tap of friction.
  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Sign out of Spotly?'),
        content: const Text(
          'Your discoveries stay on this phone. You can sign back in any '
          'time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref.read(authRepositoryProvider).signOut();
    // No navigation here: the router already redirects on auth state, and
    // pushing from this side would race it.
  }
}

class _Header extends StatelessWidget {
  final SpotlyUser user;
  const _Header({required this.user});

  @override
  Widget build(BuildContext context) {
    final photo = user.photoUrl;
    final since = '${_months[user.createdAt.month - 1]} ${user.createdAt.year}';
    final hasPhoto = photo != null && photo.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.surface,
              border: Border.all(color: AppColors.primary, width: 2),
              image: hasPhoto
                  ? DecorationImage(
                      image: NetworkImage(photo),
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            alignment: Alignment.center,
            // Every seeded user has a null photoUrl, so the initial is the
            // common path rather than the fallback.
            child: hasPhoto
                ? null
                : Text(
                    user.displayName.characters.first.toUpperCase(),
                    style: const TextStyle(
                      fontFamily: 'Fredoka',
                      fontSize: 30,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  style: const TextStyle(
                    fontFamily: 'Fredoka',
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Spotting since $since',
                  style: const TextStyle(fontSize: 14, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown while the summary loads, or if it fails.
///
/// A row of dashes rather than a spinner: the layout does not jump when the
/// real numbers arrive, and a failed summary is not a failed profile.
class _StatsPlaceholder extends StatelessWidget {
  const _StatsPlaceholder();

  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.surface,
    padding: const EdgeInsets.all(24),
    child: const Row(
      children: [
        Expanded(child: _Dash(label: 'Discovered')),
        Expanded(child: _Dash(label: 'Species')),
        Expanded(child: _Dash(label: 'Areas')),
      ],
    ),
  );
}

class _Dash extends StatelessWidget {
  final String label;
  const _Dash({required this.label});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Text(
        '—',
        style: TextStyle(
          fontFamily: 'Fredoka',
          fontSize: 26,
          color: AppColors.muted,
        ),
      ),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
    ],
  );
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  const _Row({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final tint = danger ? AppColors.injured : AppColors.text;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Row(
          children: [
            Icon(icon, size: 22, color: tint),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: tint,
                ),
              ),
            ),
            if (!danger)
              const Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: AppColors.muted,
              ),
          ],
        ),
      ),
    );
  }
}

/// Whether this phone's discoveries exist anywhere but this phone.
///
/// On Profile rather than in the app bar: it is a question people ask once,
/// usually after a long walk with no signal, and a permanent indicator on
/// every screen would be anxiety furniture.
class _SyncRow extends ConsumerWidget {
  const _SyncRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncControllerProvider);

    final (icon, label, detail, tint) = switch (status.phase) {
      // Never claims anything. Until the queue has actually been read, "your
      // discoveries are safe" is a sentence the app has not earned.
      SyncPhase.unknown => (
        Icons.cloud_queue_rounded,
        'Checking backup',
        'Looking at what is saved.',
        AppColors.muted,
      ),
      SyncPhase.running => (
        Icons.sync_rounded,
        'Backing up',
        'Sending your discoveries.',
        AppColors.secondary,
      ),
      SyncPhase.offline => (
        Icons.cloud_off_rounded,
        'Waiting for signal',
        _waiting(status.pending),
        AppColors.muted,
      ),
      SyncPhase.failed => (
        Icons.error_outline_rounded,
        'Could not back up',
        _waiting(status.pending),
        AppColors.discovery,
      ),
      SyncPhase.idle when status.pending > 0 => (
        Icons.cloud_queue_rounded,
        'Not backed up yet',
        _waiting(status.pending),
        AppColors.muted,
      ),
      SyncPhase.idle => (
        Icons.cloud_done_rounded,
        'Backed up',
        // Deliberately plain. The answer to "are my discoveries safe" is yes
        // or not yet, and a timestamp invites arithmetic nobody wants to do.
        'Everything on this phone is saved.',
        AppColors.primary,
      ),
    };

    return InkWell(
      // Tapping retries. There is no other way to make it try again sooner,
      // and after a walk with no signal that is exactly what people reach for.
      onTap: status.phase == SyncPhase.running
          ? null
          : () => ref.read(syncControllerProvider.notifier).syncNow(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Row(
          children: [
            Icon(icon, size: 22, color: tint),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: tint,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (status.phase == SyncPhase.running)
              const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (status.pending > 0)
              const Icon(
                Icons.refresh_rounded,
                size: 22,
                color: AppColors.muted,
              ),
          ],
        ),
      ),
    );
  }

  /// Counted in discoveries, not rows. "18 items" means nothing; an outbox
  /// entry is an implementation detail the user never chose to have.
  static String _waiting(int pending) => pending == 1
      ? '1 change waiting to be saved.'
      : '$pending changes waiting to be saved.';
}
