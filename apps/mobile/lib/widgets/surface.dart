import 'package:flutter/material.dart';

import '../app/theme.dart';

/// The large rounded panel screens are built from, lit from above by a
/// highlight edge like the desktop overview.
class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.floating = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Lifts the panel off the page for a screen's single focus, like the card
  /// in a review.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: floating ? colors.surface : colors.background,
        borderRadius: BorderRadius.circular(radiusSurface),
        border: Border.all(color: colors.border),
        boxShadow: floating
            ? [
                BoxShadow(
                  color: dark
                      ? const Color(0x80000000)
                      : const Color(0x1A18181B),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
                if (!dark)
                  const BoxShadow(
                    color: Color(0x0D18181B),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
              ]
            : dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0F18181B),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
      ),
      // Rounded borders must share one color, so the highlight edge is
      // drawn over the straight part of the top border instead.
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Padding(padding: padding, child: child),
          Positioned(
            top: 0,
            left: radiusSurface,
            right: radiusSurface,
            child: ColoredBox(
              color: colors.highlight,
              child: const SizedBox(height: 1),
            ),
          ),
        ],
      ),
    );
  }
}
