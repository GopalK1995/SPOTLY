import 'dart:io';

import 'package:flutter/material.dart';

/// Renders an animal's photo from either kind of path.
///
/// Seeded animals carry asset paths (`assets/mock/dog.jpg`); captured animals
/// carry a file path on disk. `Image.asset` cannot load the latter, so before
/// this widget existed every captured photo fell back to the paw glyph — and
/// the `errorBuilder` hid the failure rather than surfacing it.
class AnimalPhoto extends StatelessWidget {
  final String path;
  final double? size;
  final BoxFit fit;
  final Widget Function()? fallback;

  const AnimalPhoto({
    super.key,
    required this.path,
    this.size,
    this.fit = BoxFit.cover,
    this.fallback,
  });

  /// The provider this widget will use for [path].
  ///
  /// Exposed so a caller can `precacheImage` it first. Both `Image.asset` and
  /// `Image.file` resolve **asynchronously**, so anything that paints a single
  /// frame — the offscreen share-card render — draws neither the photo nor its
  /// `errorBuilder` fallback, and comes out with an empty ring. Found by
  /// looking at a rendered PNG, not by a test.
  static ImageProvider providerFor(String path) =>
      path.startsWith('assets/') ? AssetImage(path) : FileImage(File(path));

  @override
  Widget build(BuildContext context) {
    Widget onError(BuildContext _, Object _, StackTrace? _) =>
        fallback?.call() ?? const SizedBox.shrink();

    return Image(
      image: providerFor(path),
      width: size,
      height: size,
      fit: fit,
      errorBuilder: onError,
    );
  }
}
