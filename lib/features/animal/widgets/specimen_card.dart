import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/animal_profile.dart';
import '../../../shared/models/rarity_tier.dart';
import '../../../shared/widgets/animal_photo.dart';

const _tierNames = {
  RarityTier.common: 'COMMON',
  RarityTier.uncommon: 'UNCOMMON',
  RarityTier.rare: 'RARE',
  RarityTier.epic: 'EPIC',
  RarityTier.legendary: 'LEGENDARY',
};

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The animal you found, as a card worth keeping.
///
/// Your photo is the card face, the name you gave it sits in a badge that
/// breaks the photo's edge, and the tier is the card stock rather than a chip
/// beside the name.
///
/// Replaces a 148px circular avatar above a stats strip. The circle was the
/// tell: a circular crop reads as a profile picture, a full bleed frame reads
/// as a specimen.
class SpecimenCard extends StatefulWidget {
  final AnimalProfile profile;

  const SpecimenCard({super.key, required this.profile});

  @override
  State<SpecimenCard> createState() => _SpecimenCardState();
}

class _SpecimenCardState extends State<SpecimenCard> {
  AnimationController? _sweep;

  AnimalProfile get profile => widget.profile;

  @override
  Widget build(BuildContext context) {
    final tier = profile.species?.rarity ?? RarityTier.common;
    final edge = AppColors.rarity(tier);
    final wash = AppColors.rarityWash(tier);
    final ink = AppColors.rarityInk(tier);

    // The sweep plays once on entry and again on tap, never on a loop. A
    // repeating shimmer pins the frame pipeline open for as long as the screen
    // is up, which costs battery on a phone already running GPS and a camera,
    // and no test can pumpAndSettle past it. Tapping to catch the light is
    // also the gesture a real foil card asks for.
    final animate = !MediaQuery.disableAnimationsOf(context);

    final face = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            AspectRatio(
              aspectRatio: 1 / 0.92,
              child: AnimalPhoto(
                path: profile.animal.photoUrl,
                fit: BoxFit.cover,
                fallback: () => ColoredBox(
                  color: edge.withValues(alpha: 0.22),
                  child: Icon(Icons.pets, color: ink, size: 84),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: _Chip(
                label: _tierNames[tier]!,
                background: ink,
                foreground: wash,
              ),
            ),
            // Breaks the photo's edge on purpose: the name belongs to the
            // animal, not to a caption underneath it.
            Positioned(
              bottom: -19,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: wash, width: 3),
                ),
                child: Text(
                  profile.animal.name.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'Fredoka',
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: wash,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 34, 16, 14),
          child: Column(children: _attributes(ink)),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [edge, wash, edge],
            stops: const [0, 0.55, 1],
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: ColoredBox(
            color: wash,
            child: animate
                ? GestureDetector(
                    onTap: () => _sweep?.forward(from: 0),
                    child: face
                        .animate(onInit: (c) => _sweep = c)
                        .shimmer(
                          delay: 260.ms,
                          duration: 1500.ms,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                  )
                : face,
          ),
        ),
      ),
    );
  }

  /// Four attributes, every one already stored. Nothing invented.
  List<Widget> _attributes(Color ink) {
    final spotted = profile.firstSpotted;
    final by = profile.firstDiscoverer;
    final place = profile.animal.discoveryPlace?.trim();
    final marks = profile.characteristics;

    return [
      _Attr(
        ink: ink,
        label: 'Species',
        value: profile.species?.name ?? 'Unknown',
        first: true,
      ),
      if (spotted != null)
        _Attr(
          ink: ink,
          label: 'First spotted',
          value: by == null
              ? '${spotted.day} ${_months[spotted.month - 1]}'
              : '${spotted.day} ${_months[spotted.month - 1]}, by $by',
        ),
      // Omitted rather than shown empty: an animal captured offline has no
      // place, and a blank row reads as a defect.
      if (place != null && place.isNotEmpty)
        _Attr(ink: ink, label: 'Found in', value: place),
      if (marks.isNotEmpty)
        _Attr(ink: ink, label: 'Marks', value: marks.join(', ')),
    ];
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;

  const _Chip({
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontFamily: 'Fredoka',
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.6,
        color: foreground,
      ),
    ),
  );
}

/// One labelled row on the card face, after Duolingo's collectible.
///
/// Type floor is 12px throughout: the label sits at 12 and clears 4.5:1
/// against the wash it is printed on.
class _Attr extends StatelessWidget {
  final Color ink;
  final String label;
  final String value;
  final bool first;

  const _Attr({
    required this.ink,
    required this.label,
    required this.value,
    this.first = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 11),
    decoration: BoxDecoration(
      border: first
          ? null
          : Border(top: BorderSide(color: ink.withValues(alpha: 0.16))),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
            color: ink.withValues(alpha: 0.66),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ),
      ],
    ),
  );
}
