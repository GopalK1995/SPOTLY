import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/earned_badge.dart';
import '../../../shared/widgets/spotly_button.dart';

/// The one moment in Spotly that interrupts.
///
/// Everything else in the app waits its turn: notifications queue in the
/// shade, the field guide sits behind a tab. Earning a badge takes the screen,
/// and it is worth taking precisely because nothing else does.
///
/// Dismissable by tapping anywhere, not only the button. A celebration you
/// cannot skip is a nuisance the second time you see it.
class BadgeCelebration extends StatefulWidget {
  final EarnedBadge badge;
  final VoidCallback onDismiss;

  const BadgeCelebration({
    super.key,
    required this.badge,
    required this.onDismiss,
  });

  @override
  State<BadgeCelebration> createState() => _BadgeCelebrationState();
}

class _BadgeCelebrationState extends State<BadgeCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    final animate = !WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;

    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
      // Jumps to the settled state when animation is off. The badge still
      // gets its moment; it simply does not fly in.
      value: animate ? 0 : 1,
    );
    if (animate) {
      _c.forward();
      HapticFeedback.mediumImpact();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The badge's own colour would be the obvious choice and is the wrong one:
    // every badge icon is amber, so every celebration would look identical.
    // Gold reads as "an award" regardless of which award it is.
    const colour = AppColors.discovery;

    final pop = CurvedAnimation(
      parent: _c,
      // Ends at 0.45 so the scale finishes while the particles are still in
      // flight: the badge lands, then the confetti falls past it.
      curve: const Interval(0, 0.45, curve: Curves.elasticOut),
    );

    return Semantics(
      liveRegion: true,
      label: 'Badge earned. ${widget.badge.name}. ${widget.badge.description}',
      child: GestureDetector(
        onTap: widget.onDismiss,
        behavior: HitTestBehavior.opaque,
        child: ColoredBox(
          // Not opaque: the screen you were on stays visible underneath, so
          // this reads as something happening ON your collection rather than
          // as a different page.
          color: AppColors.bg.withValues(alpha: 0.92),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (context, _) =>
                        CustomPaint(painter: _Confetti(_c.value, colour)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ScaleTransition(
                      scale: pop,
                      child: Container(
                        width: 132,
                        height: 132,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colour.withValues(alpha: 0.16),
                          border: Border.all(color: colour, width: 4),
                        ),
                        child: Icon(
                          Icons.military_tech_rounded,
                          size: 68,
                          color: colour,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      // Second person. "Badge earned" is a log line; this is
                      // addressed to the person who earned it.
                      'You earned a badge!',
                      style: TextStyle(
                        fontFamily: 'Fredoka',
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.badge.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Fredoka',
                        fontSize: 34,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.badge.description,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.4,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 36),
                    SpotlyButton(
                      label: 'Nice',
                      icon: Icons.check_rounded,
                      onPressed: widget.onDismiss,
                      expand: false,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paper, falling.
///
/// Hand-drawn rather than a package: it is forty lines, it needs no assets,
/// and it is the only place in the app that wants particles. A dependency
/// whose whole job is one screen is a dependency to update forever.
class _Confetti extends CustomPainter {
  final double t;
  final Color colour;

  /// A fixed seed, so the same celebration draws the same way on every frame
  /// and the pieces do not jitter between rebuilds.
  static final _rnd = math.Random(20260915);
  static final _pieces = List.generate(
    44,
    (_) => (
      x: _rnd.nextDouble(),
      delay: _rnd.nextDouble() * 0.25,
      drift: _rnd.nextDouble() * 2 - 1,
      spin: _rnd.nextDouble() * 6,
      size: 5.0 + _rnd.nextDouble() * 6,
      tint: _rnd.nextInt(3),
    ),
  );

  const _Confetti(this.t, this.colour);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();

    for (final p in _pieces) {
      final local = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (local <= 0) continue;

      // Falls the full height plus a screen, so pieces leave rather than
      // piling up at the bottom edge.
      final y = -60 + local * (size.height + 120);
      final x = p.x * size.width + p.drift * 46 * local;

      // Fades over the last third, so nothing blinks out mid-screen.
      final fade = ((1 - local) * 3).clamp(0.0, 1.0);
      paint.color = switch (p.tint) {
        0 => colour,
        1 => AppColors.primary,
        _ => AppColors.secondary,
      }.withValues(alpha: fade);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin + local * 7);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size,
          height: p.size * 0.55,
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.t != t || old.colour != colour;
}
