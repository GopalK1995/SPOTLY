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

  bool get _isAsset => path.startsWith('assets/');

  @override
  Widget build(BuildContext context) {
    Widget onError(BuildContext _, Object _, StackTrace? _) =>
        fallback?.call() ?? const SizedBox.shrink();

    return _isAsset
        ? Image.asset(
            path,
            width: size,
            height: size,
            fit: fit,
            errorBuilder: onError,
          )
        : Image.file(
            File(path),
            width: size,
            height: size,
            fit: fit,
            errorBuilder: onError,
          );
  }
}
