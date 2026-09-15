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

  testWidgets('the fallback fills a loosely constrained slot', (tester) async {
    // The geometry the deck card actually uses: Expanded inside a Column, so
    // the height is tight and the width is LOOSE. That is the condition the
    // bug needed -- returned raw, the fallback took its icon's width and
    // painted a narrow stripe down the middle of a 104px card.
    //
    // A SizedBox parent does NOT reproduce it: tight constraints force the
    // fallback to fill whether or not the widget asks it to, so the first
    // version of this test passed against the bug.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              height: 120,
              child: Column(
                children: [
                  Expanded(
                    child: AnimalPhoto(
                      path: 'assets/does-not-exist.jpg',
                      fallback: () => const ColoredBox(
                        color: Color(0xFF22C55E),
                        child: Icon(Icons.pets, size: 24),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scoped to the widget under test: `.first` matches the Scaffold's own
    // ColoredBox and reports the whole 800x600 test surface.
    expect(
      tester.getSize(
        find.descendant(
          of: find.byType(AnimalPhoto),
          matching: find.byType(ColoredBox),
        ),
      ),
      const Size(200, 120),
    );
  });
}
