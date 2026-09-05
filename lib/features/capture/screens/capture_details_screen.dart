import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/health_observation.dart';
import '../../../shared/widgets/animal_photo.dart';
import '../../explore/explore_providers.dart';
import '../capture_providers.dart';

/// Screen 2 of 3: species, name, characteristics, observation.
///
/// One scrolling form rather than a wizard, so the whole ask is visible before
/// answering begins — PRD §11 lists these as four steps, but four screens for
/// something done one-handed in the street is punishing.
class CaptureDetailsScreen extends ConsumerWidget {
  const CaptureDetailsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(captureDraftProvider);
    final notifier = ref.read(captureDraftProvider.notifier);
    final speciesAsync = ref.watch(speciesByIdProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('About this spot'),
        backgroundColor: AppColors.background,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (draft.photoPath != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: AnimalPhoto(path: draft.photoPath!, fit: BoxFit.cover),
              ),
            ),
          const SizedBox(height: 24),

          Text(
            'What is it?',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          switch (speciesAsync) {
            AsyncData(value: final byId) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in byId.values)
                  ChoiceChip(
                    label: Text(s.name),
                    selected: draft.speciesId == s.id,
                    onSelected: (_) => notifier.species(s.id),
                  ),
              ],
            ),
            AsyncError() => const Text('Species list unavailable'),
            _ => const Center(child: CircularProgressIndicator()),
          },
          const SizedBox(height: 24),

          Text(
            'Give it a name',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextField(
            onChanged: notifier.name,
            decoration: InputDecoration(
              hintText: 'Bruno',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          const SizedBox(height: 24),

          Text(
            'Anything distinctive?',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            'Optional — brown coat, bent left ear, blue collar',
            style: text.bodySmall?.copyWith(
              color: AppColors.ink.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            onChanged: notifier.characteristics,
            maxLines: 2,
            decoration: InputDecoration(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          const SizedBox(height: 24),

          Text(
            'How did it look?',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final o in HealthObservation.values)
            RadioListTile<HealthObservation>(
              value: o,
              // ignore: deprecated_member_use
              groupValue: draft.health,
              // ignore: deprecated_member_use
              onChanged: (v) => v == null ? null : notifier.health(v),
              title: Text(o.label),
              contentPadding: EdgeInsets.zero,
            ),
          const SizedBox(height: 8),
          // Sits directly beneath the picker, where the claim is being made —
          // not on the next screen where it reads as boilerplate.
          Text(
            HealthObservation.disclaimer,
            style: text.bodySmall?.copyWith(
              color: AppColors.ink.withValues(alpha: 0.55),
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 28),

          FilledButton(
            onPressed: draft.isComplete
                ? () => context.push('/capture/confirm')
                : null,
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}
