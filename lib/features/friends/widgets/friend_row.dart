import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/spotly_user.dart';

/// One person, in either section of the Friends tab.
///
/// Deliberately carries no dates, no counts and no last activity. §16 rules
/// out a social feed, and a row that says "3 discoveries · 2 days ago" is the
/// first line of one.
class FriendRow extends StatelessWidget {
  final SpotlyUser user;

  /// Shown for someone you have not added yet. Null for an existing friend,
  /// who gets a chevron instead.
  final VoidCallback? onAdd;

  final VoidCallback? onTap;

  const FriendRow({super.key, required this.user, this.onAdd, this.onTap});

  @override
  Widget build(BuildContext context) {
    final initial = user.displayName.trim().isEmpty
        ? '?'
        : user.displayName.trim()[0].toUpperCase();

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withValues(alpha: 0.16),
              ),
              child: Text(
                initial,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                user.displayName,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onAdd != null)
              TextButton(onPressed: onAdd, child: const Text('Add'))
            else if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.ink.withValues(alpha: 0.35),
              ),
          ],
        ),
      ),
    );
  }
}
