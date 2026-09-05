import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Shared layout for every onboarding step: a progress row, a big rounded
/// illustration slot, a title, a body, and one or two actions pinned to the
/// bottom. Keeping this in one place is what stops the six screens drifting
/// apart visually.
class OnboardingScaffold extends StatelessWidget {
  /// 1-based position in the flow, used for the progress dots.
  final int step;
  static const totalSteps = 5;

  final IconData icon;
  final String title;
  final String body;
  final Widget action;
  final Widget? secondary;

  const OnboardingScaffold({
    super.key,
    required this.step,
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ProgressDots(step: step),
              const Spacer(),
              Container(
                height: 180,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Icon(icon, size: 84, color: AppColors.primary),
              ),
              const SizedBox(height: 32),
              Text(title,
                  textAlign: TextAlign.center,
                  style: text.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text(body,
                  textAlign: TextAlign.center,
                  style: text.bodyLarge?.copyWith(
                      color: AppColors.ink.withValues(alpha: 0.65))),
              const Spacer(),
              action,
              if (secondary != null) ...[
                const SizedBox(height: 8),
                secondary!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  final int step;
  const _ProgressDots({required this.step});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(OnboardingScaffold.totalSteps, (i) {
        final active = i < step;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          height: 8,
          width: active ? 28 : 8,
          decoration: BoxDecoration(
            color: active
                ? AppColors.primary
                : AppColors.ink.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}
