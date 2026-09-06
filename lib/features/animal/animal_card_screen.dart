import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/models/animal_profile.dart';
import '../../shared/widgets/animal_photo.dart';
import 'animal_providers.dart';
import 'share_providers.dart';
import 'widgets/share_card.dart';
import 'widgets/confirm_sighting_sheet.dart';
import 'widgets/journey_timeline.dart';
import 'widgets/observation_bars.dart';
import 'widgets/specimen_card.dart';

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

    // No Scaffold app bar. A transparent one stays pinned above the scroll
    // view, and device verification showed the back arrow landing on top of
    // "COMMUNITY OBSERVATIONS" as soon as the card was scrolled. The button
    // now sits inside the header and scrolls away with it.
    return Scaffold(
      backgroundColor: AppColors.background,
      body: profile.when(
        loading: () => const _Message(null),
        error: (_, _) => const _Message('Could not load this animal.'),
        data: (p) => p == null
            ? const _Message("We couldn't find this animal.")
            : _Card(profile: p),
      ),
    );
  }
}

/// A centred message, or a spinner when [text] is null.
///
/// Carries its own back button: a card that fails to load still has to be
/// escapable without relying on the system gesture.
class _Message extends StatelessWidget {
  final String? text;
  const _Message(this.text);

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Stack(
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: text == null
                ? const CircularProgressIndicator()
                : Text(text!, textAlign: TextAlign.center),
          ),
        ),
        const Align(alignment: Alignment.topLeft, child: _BackButton()),
      ],
    ),
  );
}

/// Sits on the app ground, never on the card.
///
/// It used to be [Positioned] over the header image, which worked while the
/// header was a dark photograph. The card replaced that with a pale printed
/// stock, and a light icon laid on a lavender wash is not a low contrast
/// control so much as an invisible one. Device verification caught it; no
/// widget test could, because they all pass with an unreadable colour.
class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.arrow_back),
    color: AppColors.text,
    onPressed: () => Navigator.of(context).maybePop(),
  );
}

class _Card extends StatelessWidget {
  final AnimalProfile profile;
  const _Card({required this.profile});

  @override
  Widget build(BuildContext context) {
    return ListView(
      // The top inset is the card's, not the screen's: a ListView draws from
      // y=0, so without this the status bar clock sits on the card face.
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 4,
        bottom: 40,
      ),
      children: [
        // Controls above the card rather than over it. The card is an object
        // on the page; chrome laid across its face fights that reading, and
        // scrolls away with it either way.
        Row(
          children: [
            const _BackButton(),
            const Spacer(),
            _ShareButton(profile: profile),
          ],
        ),
        SpecimenCard(profile: profile),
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
                profile.animal.approxLocation,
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

/// Sends §23's card to the platform share sheet.
///
/// Sits beside [_BackButton] rather than in an app bar: Phase 4 removed the
/// bar so the back button could scroll away with the header, and a share
/// action pinned above scrolled content would land on the text.
class _ShareButton extends ConsumerStatefulWidget {
  final AnimalProfile profile;
  const _ShareButton({required this.profile});

  @override
  ConsumerState<_ShareButton> createState() => _ShareButtonState();
}

class _ShareButtonState extends ConsumerState<_ShareButton> {
  bool _sharing = false;

  Future<void> _share() async {
    // Guarded, not merely disabled: two taps in one frame would open two
    // sheets. The same trap Phase 3's publish and Phase 4's confirm hit.
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      // Resolve the photo *before* rendering, and decide synchronously
      // whether there is one. The offscreen render paints a single frame, so
      // an unresolved image draws neither the photo nor its fallback and the
      // card comes out with an empty ring. Precaching alone is not enough: a
      // missing asset never enters the cache, and its error path is async too.
      final photo = await _resolvePhoto(widget.profile.animal.photoUrl);

      // The image is optional by design. If the offscreen render fails --
      // and it does, on some devices -- the text still goes.
      final path = await ref.read(shareCardRendererProvider)(
        widget.profile,
        photo: photo,
      );
      await ref
          .read(shareServiceProvider)
          .share(text: shareTextFor(widget.profile), imagePath: path);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not share this animal.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// The animal's image if it loads, null if it does not.
  Future<ImageProvider?> _resolvePhoto(String path) async {
    final provider = AnimalPhoto.providerFor(path);
    var ok = true;
    await precacheImage(provider, context, onError: (_, _) => ok = false);
    return ok ? provider : null;
  }

  @override
  Widget build(BuildContext context) => IconButton(
    icon: _sharing
        ? const SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.ios_share),
    color: AppColors.text,
    onPressed: _sharing ? null : _share,
  );
}
