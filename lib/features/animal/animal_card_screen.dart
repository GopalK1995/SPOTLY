import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/models/animal_profile.dart';
import 'animal_providers.dart';
import 'widgets/confirm_sighting_sheet.dart';
import 'widgets/journey_timeline.dart';
import 'widgets/observation_bars.dart';
import 'widgets/rarity_header.dart';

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

/// `23 Aug`. Top-level so Task 4's timeline formats dates identically without
/// the card passing a closure it would then have to keep in sync.
String formatDay(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// One animal as a collectible card.
///
/// A route of its own, keyed by id, rather than a taller bottom sheet — so
/// Phase 5's Discoveries grid opens the same screen without refactoring it,
/// and so it is deep-linkable.
class AnimalCardScreen extends ConsumerWidget {
  final String animalId;
  const AnimalCardScreen({super.key, required this.animalId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(animalProfileProvider(animalId));

    return Scaffold(
      backgroundColor: AppColors.background,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.ink,
      ),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const _Message('Could not load this animal.'),
        data: (p) => p == null
            ? const _Message("We couldn't find this animal.")
            : _Card(profile: p),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  const _Message(this.text);

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

class _Card extends StatelessWidget {
  final AnimalProfile profile;
  const _Card({required this.profile});

  @override
  Widget build(BuildContext context) {
    final first = profile.firstSpotted;

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        RarityHeader(
          name: profile.animal.name,
          speciesName: profile.species?.name ?? 'Species unknown',
          tier: profile.species?.rarity,
          photoPath: profile.animal.photoUrl,
        ),
        _Section(
          child: Row(
            children: [
              Expanded(
                child: _Stat(
                  // The derived count, not `animal.sightingCount` -- same
                  // number today, but only one of them stays true.
                  value: '${profile.sightingCount}',
                  label: 'Sightings',
                ),
              ),
              Expanded(
                child: _Stat(
                  value: '${profile.discovererCount}',
                  label: 'Discoverers',
                ),
              ),
              Expanded(
                child: _Stat(
                  value: first == null ? '—' : formatDay(first),
                  label: 'First spotted',
                ),
              ),
            ],
          ),
        ),
        if (profile.characteristics.isNotEmpty)
          _Section(
            title: 'CHARACTERISTICS',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in profile.characteristics) _Bullet(text: c),
              ],
            ),
          ),
        _Section(
          title: 'COMMUNITY OBSERVATIONS',
          child: ObservationBars(counts: profile.observations),
        ),
        _Section(
          title: "${profile.animal.name.toUpperCase()}'S JOURNEY",
          child: JourneyTimeline(
            journey: profile.journey,
            animalName: profile.animal.name,
            formatDate: formatDay,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              // The sheet is a ConsumerStatefulWidget and reads providers
              // itself, so this card stays stateless and needs no ref.
              onPressed: () => showConfirmSightingSheet(
                context,
                profile.animal.id,
                profile.animal.name,
              ),
              icon: const Icon(Icons.visibility_outlined),
              label: Text('I found ${profile.animal.name}'),
            ),
          ),
        ),
      ],
    );
  }
}

/// A titled block on the card. Every section shares one padding and separation
/// treatment, so adding Task 4's timeline is not a fresh decision about
/// spacing.
class _Section extends StatelessWidget {
  final String? title;
  final Widget child;
  const _Section({this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                letterSpacing: 1.1,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        value,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 20,
          // Tabular figures so the row does not jitter as counts change width
          // -- the same reason the detail sheet uses them.
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: AppColors.ink.withValues(alpha: 0.55),
        ),
      ),
    ],
  );
}

class _Bullet extends StatelessWidget {
  final String text;
  const _Bullet({required this.text});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(text, style: const TextStyle(fontSize: 13)),
  );
}
