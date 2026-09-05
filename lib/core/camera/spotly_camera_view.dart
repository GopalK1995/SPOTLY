import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// The one file in this app allowed to import `package:camera`.
///
/// A presentational widget: it shows a viewfinder and a shutter, and hands the
/// captured file's path back through [onCaptured]. It knows nothing about
/// animals, species or the database — `lib/features/capture/` owns all of that
/// and never names the vendor. The same boundary shape as `SpotlyMapView`'s
/// `markerBuilder`.
///
/// **On the emulator:** the virtual camera is a synthetic scene and
/// initialisation is unreliable. [errorBuilder] exists so a failure shows a
/// readable message instead of a frozen black rectangle.
class SpotlyCameraView extends StatefulWidget {
  final void Function(String tempPath) onCaptured;
  final VoidCallback onCancel;
  final Widget Function(Object error)? errorBuilder;

  const SpotlyCameraView({
    super.key,
    required this.onCaptured,
    required this.onCancel,
    this.errorBuilder,
  });

  @override
  State<SpotlyCameraView> createState() => _SpotlyCameraViewState();
}

class _SpotlyCameraViewState extends State<SpotlyCameraView>
    with WidgetsBindingObserver {
  CameraController? _controller;
  Object? _error;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('No camera on this device');
      final controller = CameraController(
        cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Releasing the camera when backgrounded is not optional: Android revokes
  /// it anyway, and a controller left holding a dead handle throws on resume.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      controller.dispose();
      _controller = null;
    } else if (state == AppLifecycleState.resumed) {
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _shutter() async {
    final controller = _controller;
    if (controller == null || _capturing) return;
    setState(() => _capturing = true);
    try {
      final file = await controller.takePicture();
      widget.onCaptured(file.path);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return widget.errorBuilder?.call(error) ??
          _DefaultCameraError(error: error);
    }

    final controller = _controller;
    if (controller == null) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreview(controller),
        Positioned(
          left: 0,
          right: 0,
          bottom: 40,
          child: Center(
            child: _ShutterButton(busy: _capturing, onPressed: _shutter),
          ),
        ),
        Positioned(
          left: 8,
          top: 8,
          child: SafeArea(
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: widget.onCancel,
            ),
          ),
        ),
      ],
    );
  }
}

class _ShutterButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;

  const _ShutterButton({required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Take photo',
      child: GestureDetector(
        onTap: busy ? null : onPressed,
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: busy ? 0.4 : 0.9),
            border: Border.all(color: AppColors.primary, width: 4),
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(22),
                  child: CircularProgressIndicator(strokeWidth: 3),
                )
              : null,
        ),
      ),
    );
  }
}

class _DefaultCameraError extends StatelessWidget {
  final Object error;
  const _DefaultCameraError({required this.error});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                size: 56,
                color: Colors.white54,
              ),
              const SizedBox(height: 16),
              const Text(
                'The camera is not available',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Check that Spotly has camera permission, then try again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
