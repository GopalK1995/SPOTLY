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
    // The fallback fills the same box the photo would have.
    //
    // Returned raw it sizes to ITSELF, and every caller until the Phase 9 deck
    // happened to constrain it anyway — a fixed circle, an AspectRatio. The
    // deck card is the first to hand it an open slot, and the paw rendered as
    // a narrow vertical stripe down the middle of the card. Found by looking
    // at it; no test could have, because the widget was doing exactly what it
    // was told.
    Widget onError(BuildContext _, Object _, StackTrace? _) => fallback == null
        ? const SizedBox.shrink()
        : SizedBox(
            width: size ?? double.infinity,
            height: size ?? double.infinity,
            child: fallback!(),
          );

    return Image(
      image: providerFor(path),
      width: size,
      height: size,
      fit: fit,
      errorBuilder: onError,
    );
  }
}
