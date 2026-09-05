import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/widgets/animal_photo.dart';

void main() {
  testWidgets('an asset path renders as an asset image', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AnimalPhoto(path: 'assets/mock/dog.jpg', size: 56),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
  });

  testWidgets('a file path renders as a file image, not an asset', (
    tester,
  ) async {
    // The bug this widget exists to prevent: Image.asset cannot load a file
    // path, so every captured photo would fall back to the paw glyph -- and
    // the errorBuilder would hide the failure rather than surface it.
    await tester.pumpWidget(
      const MaterialApp(
        home: AnimalPhoto(
          path: '/data/user/0/app/files/photos/a1.jpg',
          size: 56,
        ),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<FileImage>());
  });
}
