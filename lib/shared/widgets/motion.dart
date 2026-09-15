import 'package:flutter/material.dart';

/// How far apart consecutive children arrive. From the style lock.
///
/// Small enough to read as one motion rather than a queue, large enough that
/// the eye follows a direction down the list.
const staggerStep = Duration(milliseconds: 22);

const _entranceDuration = Duration(milliseconds: 180);
const _countDuration = Duration(milliseconds: 600);

/// A number that arrives rather than appears.
///
/// **Correct with animations off.** If the platform disables animation this
/// renders [value] on the first frame instead of animating from zero — a
/// count-up whose animation never runs would otherwise show `0` forever, which
/// is not a missing flourish, it is the wrong number on the screen.
class CountUp extends StatelessWidget {
  final int value;
  final TextStyle? style;

  const CountUp({super.key, required this.value, this.style});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text('$value', style: style);
    }

    return TweenAnimationBuilder<double>(
      // From 0 every time the value changes rather than from the previous
      // value: this is used for totals a screen shows on entry, and a tween
      // between two totals reads as a correction rather than an arrival.
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: _countDuration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('${v.round()}', style: style),
    );
  }
}

/// Children that arrive one after another, [staggerStep] apart.
///
/// A [Column], not a [ListView]: the lists this is used for are short and
/// already inside a scrollable. Nesting a second scrollable is the bug that
/// makes a page scroll in two places at once.
class StaggeredList extends StatelessWidget {
  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;

  const StaggeredList({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
  });

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++)
          _Entrance(
            // The index is in the key so that reordering or inserting does not
            // replay the entrance for children that were already on screen.
            key: ValueKey(i),
            delay: staggerStep * i,
            animate: animate,
            child: children[i],
          ),
      ],
    );
  }
}

class _Entrance extends StatefulWidget {
  final Widget child;
  final Duration delay;
  final bool animate;

  const _Entrance({
    super.key,
    required this.child,
    required this.delay,
    required this.animate,
  });

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _entranceDuration,
    // Starts finished when animation is off, so the very first frame is the
    // settled state and no child is ever left invisible.
    value: widget.animate ? 0 : 1,
  );

  late final Animation<double> _curved = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOut,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _start();
  }

  Future<void> _start() async {
    if (widget.delay > Duration.zero) {
      await Future<void>.delayed(widget.delay);
    }
    // The delay outlives the widget if the user leaves quickly, and forwarding
    // a disposed controller throws.
    if (mounted) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curved,
    builder: (context, child) => Opacity(
      opacity: _curved.value,
      // 8px, and downward: the child settles into place rather than flying in.
      child: Transform.translate(
        offset: Offset(0, 8 * (1 - _curved.value)),
        child: child,
      ),
    ),
    child: widget.child,
  );
}
