import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';

/// The circular score gauge; fills up to [value] when it first appears.
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.value});

  /// 0-100, or null while there is no score yet.
  final int? value;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final target = (value ?? 0) / 100;
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: value == null
          ? tr('Noch kein Score')
          : tr('Score {value} von 100', {'value': value!}),
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 148,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: animate ? 0 : target, end: target),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, progress, child) => CustomPaint(
            painter: _RingPainter(
              progress: progress,
              track: colors.track,
              fill: colors.accent,
            ),
            child: child,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value?.toString() ?? '–',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w600,
                    height: 1,
                    letterSpacing: -1.4,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('von 100'),
                  style: TextStyle(fontSize: 12, color: colors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.track,
    required this.fill,
  });

  static const _stroke = 12.0;

  final double progress;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      0,
      0,
      size.width,
      size.height,
    ).deflate(_stroke / 2 + 4);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = track);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        paint..color = fill,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}
