import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/rarity_tier.dart';
import '../../../shared/widgets/animal_photo.dart';

const _tierNames = {
  RarityTier.common: 'COMMON',
  RarityTier.uncommon: 'UNCOMMON',
  RarityTier.rare: 'RARE',
  RarityTier.epic: 'EPIC',
  RarityTier.legendary: 'LEGENDARY',
};

/// The top of the card: photo, name, species, tier badge.
///
/// Treatment escalates with the tier — flat for common and uncommon, a glow
/// from rare, an animated shimmer at legendary. Phase 0 specified this and
/// nothing has used it yet; a legendary loris should look different from a
/// street dog before you read a word.
///
/// A [StatefulWidget] rather than an implicit animation because the shimmer's
/// ticker must be disposed with the route. An always-running animation on a
/// screen left open is how a phone gets warm.
class RarityHeader extends StatefulWidget {
  final String name;
  final String speciesName;
  final RarityTier? tier;

  /// Non-nullable, matching `AnimalPhoto.path` and `Animal.photoUrl`. A
  /// missing file is handled by the fallback, not by a null.
  final String photoPath;

  const RarityHeader({
    super.key,
    required this.name,
    required this.speciesName,
    required this.tier,
    required this.photoPath,
  });

  @override
  State<RarityHeader> createState() => _RarityHeaderState();
}

class _RarityHeaderState extends State<RarityHeader>
    with SingleTickerProviderStateMixin {
  AnimationController? _shimmer;

  bool get _isLegendary => widget.tier == RarityTier.legendary;
  bool get _glows =>
      widget.tier == RarityTier.rare ||
      widget.tier == RarityTier.epic ||
      _isLegendary;

  @override
  void initState() {
    super.initState();
    // Only legendaries get a ticker at all. Creating one per card and leaving
    // it stopped would still cost a frame callback for every card in Phase 5's
    // grid.
    if (_isLegendary) {
      _shimmer = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2600),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _shimmer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tier = widget.tier;
    final color = tier == null ? AppColors.primary : AppColors.rarity(tier);

    final content = Column(
      children: [
        Container(
          width: 148,
          height: 148,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 4),
            boxShadow: _glows
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.45),
                      blurRadius: 34,
                      spreadRadius: 4,
                    ),
                  ]
                : null,
          ),
          child: ClipOval(
            child: AnimalPhoto(
              path: widget.photoPath,
              fit: BoxFit.cover,
              fallback: () => ColoredBox(
                color: color.withValues(alpha: 0.18),
                child: Icon(Icons.pets, color: color, size: 56),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          widget.name,
          textAlign: TextAlign.center,
          style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          widget.speciesName,
          style: text.bodyMedium?.copyWith(
            color: AppColors.ink.withValues(alpha: 0.6),
          ),
        ),
        if (tier != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Text(
              _tierNames[tier]!,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 1.4,
              ),
            ),
          ),
        ],
      ],
    );

    return Container(
      width: double.infinity,
      // Clears the status bar and the back button that floats over this
      // header. Measured rather than hard-coded: a device with a notch or a
      // taller status bar would otherwise crop the photo.
      padding: EdgeInsets.fromLTRB(
        24,
        MediaQuery.of(context).padding.top + 56,
        24,
        28,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.22), AppColors.surface],
        ),
      ),
      child: _isLegendary
          ? AnimatedBuilder(
              animation: _shimmer!,
              // The subtree is built once and reused for every frame of the
              // animation; only the shader moves.
              child: content,
              builder: (context, child) => ShaderMask(
                blendMode: BlendMode.srcATop,
                shaderCallback: (bounds) {
                  final t = _shimmer!.value * 2 - 0.5;
                  return LinearGradient(
                    begin: Alignment(t - 0.6, -1),
                    end: Alignment(t + 0.6, 1),
                    colors: [
                      Colors.white.withValues(alpha: 0),
                      Colors.white.withValues(alpha: 0.55),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ).createShader(bounds);
                },
                child: child,
              ),
            )
          : content,
    );
  }
}
