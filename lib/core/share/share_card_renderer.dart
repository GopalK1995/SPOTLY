import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:spotly/features/animal/widgets/share_card.dart';
import 'package:spotly/shared/models/animal_profile.dart';

/// Draws [ShareCard] offscreen and writes it to a PNG.
///
/// Returns null on **any** failure. A `RepaintBoundary` outside the widget
/// tree needs its own pipeline owner and an explicit frame, and it does not
/// work everywhere — which is exactly why the caller shares text either way.
///
/// The file goes to the temp directory, not documents: it is a hand-off, not a
/// stored asset. `FilePhotoStore` owns everything that is kept.
Future<String?> renderShareCard(
  AnimalProfile profile, {
  ImageProvider? photo,
}) async {
  try {
    final boundary = RenderRepaintBoundary();
    final view = WidgetsBinding.instance.platformDispatcher.views.first;

    final renderView = RenderView(
      view: view,
      child: RenderPositionedBox(alignment: Alignment.center, child: boundary),
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints.tight(
          const Size(ShareCard.width, ShareCard.height),
        ),
        devicePixelRatio: 1.0,
      ),
    );

    final pipelineOwner = PipelineOwner()..rootNode = renderView;
    final buildOwner = BuildOwner(focusManager: FocusManager());
    renderView.prepareInitialFrame();

    final element =
        RenderObjectToWidgetAdapter<RenderBox>(
          container: boundary,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(),
              child: ShareCard(profile: profile, photo: photo),
            ),
          ),
        ).attachToRenderTree(buildOwner);

    buildOwner
      ..buildScope(element)
      ..finalizeTree();
    pipelineOwner
      ..flushLayout()
      ..flushCompositingBits()
      ..flushPaint();

    final image = await boundary.toImage(pixelRatio: 2.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return null;

    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/spotly-${profile.animal.id}-${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(bytes.buffer.asUint8List());
    return file.path;
  } catch (_) {
    // Any failure at all: no image, and the share still happens as text.
    return null;
  }
}
