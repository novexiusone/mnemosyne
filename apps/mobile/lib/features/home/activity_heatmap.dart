import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/surface.dart';
import 'home_data.dart';

const _labelWidth = 24.0;
const _gap = 3.0;
const _targetCell = 14.0;
const _minWeeks = 8;
const _weekdayLabels = {0: 'Mo', 2: 'Mi', 4: 'Fr'};

/// Same buckets as the desktop heatmap: none, 1-4, 5-14, 15-29, 30+.
int heatLevel(int count) {
  if (count <= 0) return 0;
  if (count <= 4) return 1;
  if (count <= 14) return 2;
  if (count <= 29) return 3;
  return 4;
}

int weeksThatFit(double width) {
  final grid = width - _labelWidth;
  return math.max(_minWeeks, ((grid + _gap) / (_targetCell + _gap)).floor());
}

/// Review counts per day, oldest first, for full weeks starting on Monday up
/// to [today]; days after today are left out.
List<int> heatmapCounts(List<ActivityDay> activity, DateTime today, int weeks) {
  final counts = {for (final day in activity) day.date: day.count};
  final start = DateTime(
    today.year,
    today.month,
    today.day - (today.weekday - 1) - (weeks - 1) * 7,
  );
  final days = (weeks - 1) * 7 + today.weekday;
  return [
    for (var index = 0; index < days; index++)
      counts[localDay(DateTime(start.year, start.month, start.day + index))] ??
          0,
  ];
}

class ActivityHeatmap extends StatelessWidget {
  const ActivityHeatmap({
    super.key,
    required this.activity,
    required this.today,
  });

  final List<ActivityDay> activity;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Surface(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final weeks = weeksThatFit(constraints.maxWidth);
          final counts = heatmapCounts(activity, today, weeks);
          final total = counts.fold(0, (sum, count) => sum + count);
          final cell =
              (constraints.maxWidth - _labelWidth - _gap * (weeks - 1)) / weeks;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Aktivität'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: colors.muted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                tr('{total} {unit} in {weeks} Wochen', {
                  'total': total,
                  'unit': tr(
                    total == 1 ? tr('Wiederholung') : tr('Wiederholungen'),
                  ),
                  'weeks': weeks,
                }),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 14),
              Semantics(
                label: tr(
                  'Aktivität der letzten {weeks} Wochen: {total} Wiederholungen, {days} Lerntage',
                  {
                    'weeks': weeks,
                    'total': total,
                    'days': counts.where((count) => count > 0).length,
                  },
                ),
                excludeSemantics: true,
                child: SizedBox(
                  height: cell * 7 + _gap * 6,
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _HeatmapPainter(
                      counts: counts,
                      cell: cell,
                      levels: colors.heat,
                      labelColor: colors.muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _Legend(levels: colors.heat),
            ],
          );
        },
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.levels});

  final List<Color> levels;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 12,
      color: MnemosyneColors.of(context).muted,
    );
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(tr('Weniger'), style: style),
          const SizedBox(width: 6),
          for (final color in levels)
            Container(
              width: 11,
              height: 11,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          const SizedBox(width: 6),
          Text(tr('Mehr'), style: style),
        ],
      ),
    );
  }
}

class _HeatmapPainter extends CustomPainter {
  const _HeatmapPainter({
    required this.counts,
    required this.cell,
    required this.levels,
    required this.labelColor,
  });

  final List<int> counts;
  final double cell;
  final List<Color> levels;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    for (final MapEntry(key: row, value: label) in _weekdayLabels.entries) {
      final text = TextPainter(
        text: TextSpan(
          text: tr(label),
          style: TextStyle(fontSize: 10, color: labelColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        Offset(0, row * (cell + _gap) + (cell - text.height) / 2),
      );
    }
    final paint = Paint();
    final radius = Radius.circular(math.min(3, cell / 4));
    for (var index = 0; index < counts.length; index++) {
      final column = index ~/ 7;
      final row = index % 7;
      paint.color = levels[heatLevel(counts[index])];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            _labelWidth + column * (cell + _gap),
            row * (cell + _gap),
            cell,
            cell,
          ),
          radius,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HeatmapPainter old) =>
      old.counts != counts ||
      old.cell != cell ||
      old.levels != levels ||
      old.labelColor != labelColor;
}
