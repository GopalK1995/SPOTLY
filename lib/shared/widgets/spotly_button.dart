import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';

/// The three jobs a button has in Spotly.
///
/// Each carries its own three colours rather than deriving them at build time,
/// so `test/spotly_button_test.dart` can assert the contrast of every variant
/// without pumping a widget.
enum SpotlyButtonVariant {
  /// The one thing this screen is for.
  primary(AppColors.primary, AppColors.onPrimary),

  /// Everything else. A second filled green button on a screen means neither
  /// of them is the primary action.
  neutral(AppColors.surface, AppColors.text),

  /// Leaves, deletes, signs out.
  danger(AppColors.danger, AppColors.onDanger);

  const SpotlyButtonVariant(this.face, this.label);

  /// The top surface, and the colour its label is printed on.
  final Color face;
  final Color label;

  /// The lower lip: the face darkened, never a second hue.
  ///
  /// A differently-coloured lip reads as two stacked objects. The same colour
  /// in shadow reads as one object with thickness, which is the whole illusion.
  Color get lip => Color.lerp(face, Colors.black, 0.28)!;
}

/// How much room a button takes.
enum SpotlyButtonSize {
  /// The screen's primary action.
  regular(52, 16, 20),

  /// Inline in a row, beside text it must not shout over.
  ///
  /// Three regular buttons down a list turn a quiet nudge into a wall of
  /// green: on the Friends tab they out-shouted the animals' own names, which
  /// is the opposite of what §16 asks a nearby prompt to do.
  small(40, 14, 14);

  const SpotlyButtonSize(this.faceHeight, this.fontSize, this.padding);

  final double faceHeight;
  final double fontSize;
  final double padding;
}

/// A button with a floor under it.
///
/// Duolingo's actual mechanic, which is not the colour and not the radius: the
/// button has a solid lower lip and the face physically compresses onto it
/// under the thumb. Total height never changes, so nothing below it moves —
/// what changes is which side of the face the 4px of shadow sits on.
///
/// ```
/// resting              pressed
/// ┌──────────────┐     ┌──────────────┐
/// │              │     │░░░░░░░░░░░░░░│
/// │ Find animals │     │ Find animals │
/// ├──────────────┤     └──────────────┘
/// │░░░░░░░░░░░░░░│
/// └──────────────┘
/// ```
class SpotlyButton extends StatefulWidget {
  final String label;

  /// Null disables the button. A disabled button draws no lip at all: it
  /// should not look like something that would move if you pushed it.
  final VoidCallback? onPressed;

  final SpotlyButtonVariant variant;
  final IconData? icon;

  /// Fills the width it is given. Off for buttons that sit in a row.
  final bool expand;

  final SpotlyButtonSize size;

  /// Swaps the label for a spinner and refuses presses.
  ///
  /// The button keeps its exact size while loading, so a slow publish does not
  /// make the screen reflow under the thumb that just pressed it. Three
  /// screens hand-rolled this with a SizedBox around a progress indicator and
  /// each sized it slightly differently.
  final bool loading;

  const SpotlyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = SpotlyButtonVariant.primary,
    this.icon,
    this.expand = true,
    this.loading = false,
    this.size = SpotlyButtonSize.regular,
  });

  /// How far the face travels. Also the lip's thickness, because the face
  /// lands exactly on it.
  static const depth = 4.0;

  /// The regular face height, kept for call sites that predate
  /// [SpotlyButtonSize]. Total height is this plus [depth].
  static const faceHeight = 52.0;

  @override
  State<SpotlyButton> createState() => _SpotlyButtonState();
}

class _SpotlyButtonState extends State<SpotlyButton> {
  bool _down = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  void _press(bool down) {
    if (!_enabled || _down == down) return;
    // On press *down*, not on release: the feedback belongs to the moment of
    // contact, the same instant the face moves.
    if (down) HapticFeedback.lightImpact();
    setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.variant;
    final face = _enabled ? v.face : Color.lerp(v.face, AppColors.bg, 0.55)!;
    final label = _enabled ? v.label : AppColors.muted;

    final content = widget.loading
        ? SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: label),
          )
        : Row(
            mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 20, color: label),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: widget.size.fontSize,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                    color: label,
                  ),
                ),
              ),
            ],
          );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        // Dragging off the button is how people change their mind. Without
        // this the face stays stuck down and the app looks frozen.
        onTapCancel: () => _press(false),
        onTap: _enabled ? widget.onPressed : null,
        child: SizedBox(
          height: widget.size.faceHeight + SpotlyButton.depth,
          width: widget.expand ? double.infinity : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              // No lip when disabled, so the control reads as flat rather
              // than as something that would move if you pushed it.
              color: _enabled ? v.lip : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: AnimatedPadding(
              // 70ms: fast enough to read as contact rather than as an
              // animation playing in response to contact.
              duration: const Duration(milliseconds: 70),
              curve: Curves.easeOut,
              padding: EdgeInsets.only(
                top: _down ? SpotlyButton.depth : 0,
                bottom: _down ? 0 : SpotlyButton.depth,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: face,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.size.padding,
                    ),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
