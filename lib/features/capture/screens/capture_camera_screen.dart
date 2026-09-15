import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/camera/spotly_camera_view.dart';
import '../../../shared/widgets/animal_photo.dart';
import '../capture_providers.dart';
import '../../../shared/widgets/spotly_button.dart';
import '../../../core/theme/app_colors.dart';

/// Screen 1 of 3: viewfinder, then the frozen shot with Retake / Use.
///
/// `SpotlyCameraView` is a `core/` widget; this file passes it a callback and
/// never imports `package:camera` itself.
class CaptureCameraScreen extends ConsumerStatefulWidget {
  const CaptureCameraScreen({super.key});

  @override
  ConsumerState<CaptureCameraScreen> createState() =>
      _CaptureCameraScreenState();
}

class _CaptureCameraScreenState extends ConsumerState<CaptureCameraScreen> {
  String? _shot;

  Future<void> _leave() async {
    final shot = _shot;
    if (shot != null) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Discard this spot?'),
          content: const Text('The animal may not be here when you come back.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text(
                'Discard',
                style: TextStyle(color: AppColors.injured),
              ),
            ),
          ],
        ),
      );
      if (discard != true) return;
      // Delete the temp file. Otherwise every abandoned capture leaks
      // megabytes into app storage, invisibly and forever.
      await ref.read(photoStoreProvider).discard(shot);
    }
    ref.read(captureDraftProvider.notifier).reset();
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final shot = _shot;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: shot == null
            ? SpotlyCameraView(
                onCaptured: (path) => setState(() => _shot = path),
                onCancel: _leave,
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  AnimalPhoto(path: shot, fit: BoxFit.contain),
                  // A scrim behind the controls. Without it "Retake" is white
                  // text sitting directly on the photograph, which is
                  // unreadable against a pale subject — verified on device
                  // against a light scene.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 160,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.65),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 40,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        TextButton(
                          onPressed: () async {
                            await ref.read(photoStoreProvider).discard(shot);
                            if (context.mounted) setState(() => _shot = null);
                          },
                          child: const Text(
                            'Retake',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                        SpotlyButton(
                          label: 'Use this photo',
                          expand: false,
                          onPressed: () {
                            ref
                                .read(captureDraftProvider.notifier)
                                .photoTaken(shot);
                            context.push('/capture/details');
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
