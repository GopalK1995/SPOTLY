import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/field_conduct.dart';

/// What Spotly knows, in plain words.
///
/// Static text, deliberately. A privacy page that reads live state is a page
/// that can be wrong; this one describes guarantees the code actually makes,
/// each of which is enforced by a test elsewhere in the suite.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _paragraphs = [
    (
      'Locations are approximate',
      'Every animal you publish is moved by roughly 150 metres before it is '
          'stored. Nobody sees where you actually stood, and neither do we. '
          'The map shows the moved position, not the real one.',
    ),
    (
      'Nothing has left this device',
      'Your discoveries, sightings and badges live in a database on this '
          'phone. There is no server holding them yet. Signing in identifies '
          'you; it does not upload anything.',
    ),
    (
      'Notifications stay on the phone',
      'Milestones and nearby alerts are built and shown by the app itself. '
          'No notification carries a coordinate or a distance.',
    ),
    (
      'Background location is optional',
      'It is only requested if you turn on nearby alerts, and no place is '
          'monitored while that switch is off. Turning it back off removes '
          'everything being watched.',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: AppBar(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      elevation: 0,
      title: const Text('Privacy'),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          for (final (title, body) in _paragraphs) ...[
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 22),
          ],
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: const Text(
              // §22, verbatim and from its one home, so this page and the
              // nearby prompt cannot drift apart.
              FieldConduct.responsibly,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
