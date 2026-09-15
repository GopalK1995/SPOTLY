import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotly/shared/widgets/motion.dart';

/// Wraps [child], optionally with the platform's "remove animations" setting
/// on — the accessibility case that these widgets have to stay CORRECT under,
/// not merely survive.
Widget _app(Widget child, {bool animationsOff = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: animationsOff),
  child: MaterialApp(home: Scaffold(body: child)),
);

void main() {
  group('CountUp', () {
    testWidgets('lands on its value', (tester) async {
      await tester.pumpWidget(_app(const CountUp(value: 42)));
      await tester.pumpAndSettle();

      expect(find.text('42'), findsOneWidget);
    });

    testWidgets('starts below its value and climbs', (tester) async {
      await tester.pumpWidget(_app(const CountUp(value: 42)));
      await tester.pump(const Duration(milliseconds: 1));

      // The first frame must NOT already be 42, or nothing is counting.
      expect(find.text('42'), findsNothing);

      await tester.pump(const Duration(milliseconds: 300));
      final mid = int.parse((tester.widget<Text>(find.byType(Text)).data)!);
      expect(mid, greaterThan(0));
      expect(mid, lessThan(42));

      await tester.pumpAndSettle();
      expect(find.text('42'), findsOneWidget);
    });

    testWidgets('shows the real number immediately when animations are off', (
      tester,
    ) async {
      // The test that actually matters. A count-up that animates from zero
      // and never runs displays zero forever, which is not a missing
      // animation, it is the wrong number on the screen.
      await tester.pumpWidget(
        _app(const CountUp(value: 42), animationsOff: true),
      );
      await tester.pump();

      expect(find.text('42'), findsOneWidget);
    });

    testWidgets('counts to a new value when it changes', (tester) async {
      await tester.pumpWidget(_app(const CountUp(value: 3)));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);

      await tester.pumpWidget(_app(const CountUp(value: 9)));
      await tester.pumpAndSettle();
      expect(find.text('9'), findsOneWidget);
    });

    testWidgets('zero is zero, not an empty box', (tester) async {
      await tester.pumpWidget(_app(const CountUp(value: 0)));
      await tester.pumpAndSettle();

      expect(find.text('0'), findsOneWidget);
    });
  });

  group('StaggeredList', () {
    testWidgets('every child is present once settled', (tester) async {
      await tester.pumpWidget(
        _app(
          const StaggeredList(
            children: [Text('one'), Text('two'), Text('three')],
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final s in ['one', 'two', 'three']) {
        expect(find.text(s), findsOneWidget);
      }
    });

    testWidgets('children arrive in order, not all at once', (tester) async {
      await tester.pumpWidget(
        _app(
          const StaggeredList(
            children: [Text('one'), Text('two'), Text('three')],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));

      double opacity(String s) => tester
          .widget<Opacity>(
            find.ancestor(of: find.text(s), matching: find.byType(Opacity)),
          )
          .opacity;

      // Mid-entrance the first is ahead of the last. Asserting the ORDER
      // rather than exact values, because the numbers are a curve's business.
      await tester.pump(const Duration(milliseconds: 60));
      expect(opacity('one'), greaterThan(opacity('three')));

      await tester.pumpAndSettle();
      expect(opacity('one'), 1.0);
      expect(opacity('three'), 1.0);
    });

    testWidgets('everything is fully visible on the first frame when '
        'animations are off', (tester) async {
      await tester.pumpWidget(
        _app(
          const StaggeredList(children: [Text('one'), Text('two')]),
          animationsOff: true,
        ),
      );
      await tester.pump();

      for (final s in ['one', 'two']) {
        final o = tester
            .widgetList<Opacity>(
              find.ancestor(of: find.text(s), matching: find.byType(Opacity)),
            )
            .toList();

        // Non-empty FIRST. `[].every(...)` is true, so without this the whole
        // assertion passes whenever the finder matches nothing -- which is
        // exactly how this test sat green while the entrance was mutated to
        // leave every child at zero opacity.
        expect(o, isNotEmpty, reason: '$s must be wrapped in an Opacity');
        expect(o.every((w) => w.opacity == 1.0), isTrue, reason: s);
      }
    });

    testWidgets('an empty list is not an error', (tester) async {
      await tester.pumpWidget(_app(const StaggeredList(children: [])));
      await tester.pumpAndSettle();

      expect(find.byType(StaggeredList), findsOneWidget);
    });
  });
}
