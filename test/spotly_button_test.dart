import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/widgets/spotly_button.dart';

double _luminance(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

/// The top of the label, which rides on the face.
double _faceTop(WidgetTester tester) =>
    tester.getTopLeft(find.text('Find animals')).dy;

void main() {
  testWidgets('renders its label and reports a press', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(SpotlyButton(label: 'Find animals', onPressed: () => taps++)),
    );

    expect(find.text('Find animals'), findsOneWidget);
    await tester.tap(find.byType(SpotlyButton));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('a null callback disables it and swallows the tap', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const SpotlyButton(label: 'Find animals', onPressed: null)),
    );

    // Nothing to assert a callback against, so assert the face never moves: a
    // disabled button that still compresses reads as broken rather than as
    // unavailable.
    //
    // The resting position is captured BEFORE the press. Comparing the face to
    // itself after the press is a tautology that passes against any button at
    // all, which is exactly what the first version of this test did -- and
    // mutation testing caught it sitting green while the disabled guard was
    // deleted.
    final resting = _faceTop(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SpotlyButton)),
    );
    await tester.pumpAndSettle();
    expect(_faceTop(tester), resting);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_faceTop(tester), resting);
  });

  testWidgets('the face goes down under the thumb and comes back', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(SpotlyButton(label: 'Find animals', onPressed: () {})),
    );
    final resting = _faceTop(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SpotlyButton)),
    );
    await tester.pumpAndSettle();
    final pressed = _faceTop(tester);

    expect(
      pressed,
      greaterThan(resting),
      reason: 'the face must compress toward the lip',
    );
    expect(pressed - resting, SpotlyButton.depth);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(_faceTop(tester), resting);
  });

  testWidgets('the button does not change size while being pressed', (
    tester,
  ) async {
    // This is what separates a physical press from a layout shift. If the
    // whole control grew or shrank, everything below it would jump.
    await tester.pumpWidget(
      _app(SpotlyButton(label: 'Find animals', onPressed: () {})),
    );
    final resting = tester.getSize(find.byType(SpotlyButton));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SpotlyButton)),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(SpotlyButton)), resting);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a cancelled press still releases the face', (tester) async {
    // Dragging off a button is how people change their mind. Leaving it stuck
    // down is the bug that makes an app feel broken rather than responsive.
    await tester.pumpWidget(
      _app(SpotlyButton(label: 'Find animals', onPressed: () {})),
    );
    final resting = _faceTop(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SpotlyButton)),
    );
    await tester.pumpAndSettle();
    await gesture.moveBy(const Offset(0, 400));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(_faceTop(tester), resting);
  });

  group('every variant', () {
    test('has a lip darker than its face, so it reads as one object', () {
      for (final v in SpotlyButtonVariant.values) {
        expect(
          _luminance(v.lip),
          lessThan(_luminance(v.face)),
          reason: '$v lip must be the face in shadow',
        );
      }
    });

    test('prints a legible label on its own face', () {
      for (final v in SpotlyButtonVariant.values) {
        expect(
          _contrast(v.label, v.face),
          greaterThanOrEqualTo(4.5),
          reason: '$v label on face',
        );
      }
    });
  });

  testWidgets('loading swaps the label for a spinner and refuses presses', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(
        SpotlyButton(
          label: 'Find animals',
          loading: true,
          onPressed: () => taps++,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Find animals'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.byType(SpotlyButton));
    await tester.pump();
    expect(taps, 0, reason: 'a button already working must not re-fire');
  });

  testWidgets('loading does not change the size of the button', (tester) async {
    // A slow publish must not reflow the screen under the thumb that just
    // pressed it. Three screens hand-rolled a spinner here and each sized it
    // slightly differently.
    await tester.pumpWidget(
      _app(SpotlyButton(label: 'Find animals', onPressed: () {})),
    );
    final idle = tester.getSize(find.byType(SpotlyButton));

    await tester.pumpWidget(
      _app(
        SpotlyButton(label: 'Find animals', loading: true, onPressed: () {}),
      ),
    );
    await tester.pump();

    expect(tester.getSize(find.byType(SpotlyButton)), idle);
  });

  testWidgets('a small button is shorter but still has its lip', (
    tester,
  ) async {
    // The press mechanic is the button's identity. A size variant that drops
    // the lip to save height is a different control wearing the same name.
    await tester.pumpWidget(
      _app(
        SpotlyButton(
          label: 'Find animals',
          size: SpotlyButtonSize.small,
          onPressed: () {},
        ),
      ),
    );
    final resting = _faceTop(tester);

    expect(
      tester.getSize(find.byType(SpotlyButton)).height,
      SpotlyButtonSize.small.faceHeight + SpotlyButton.depth,
    );
    expect(
      SpotlyButtonSize.small.faceHeight,
      lessThan(SpotlyButtonSize.regular.faceHeight),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SpotlyButton)),
    );
    await tester.pumpAndSettle();
    expect(_faceTop(tester) - resting, SpotlyButton.depth);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  test('every size clears the 12px type floor', () {
    for (final s in SpotlyButtonSize.values) {
      expect(s.fontSize, greaterThanOrEqualTo(12));
    }
  });

  test('every size clears the 44px minimum tap target', () {
    // Total height, lip included, is what a thumb actually lands on.
    for (final s in SpotlyButtonSize.values) {
      expect(s.faceHeight + SpotlyButton.depth, greaterThanOrEqualTo(44));
    }
  });
}
