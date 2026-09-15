import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Floating control that returns the map to the user's own location.
///
/// Sits bottom-right, clear of the navigation bar, so the thumb reaching it
/// does not cover the markers it just revealed.
///
/// Shown only when location actually resolved. A "centre on me" button that
/// cannot find "me" is worse than no button at all.
class RecentreButton extends StatelessWidget {
  final VoidCallback onPressed;

  const RecentreButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Centre the map on my location',
      child: Material(
        color: AppColors.surface,
        shape: const CircleBorder(),
        elevation: 3,
        shadowColor: AppColors.shadow.withValues(alpha: 0.4),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: const SizedBox(
            width: 48,
            height: 48,
            child: Icon(Icons.my_location, color: AppColors.primary, size: 22),
          ),
        ),
      ),
    );
  }
}
