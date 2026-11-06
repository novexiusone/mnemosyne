import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../widgets/surface.dart';
import 'home_data.dart';

const _tabular = [FontFeature.tabularFigures()];

class TodayCard extends StatelessWidget {
  const TodayCard({super.key, required this.data, required this.onStart});

  final HomeData data;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final open = data.open;
    return Surface(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Heute fällig'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '$open',
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                            letterSpacing: -0.7,
                            fontFeatures: _tabular,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            open == 0
                                ? tr('Karten')
                                : tr('Karten · ca. {minutes} Min.', {
                                    'minutes': data.minutes,
                                  }),
                            style: TextStyle(fontSize: 14, color: colors.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _Count(
                label: tr('Neu'),
                value: data.newCount,
                tone: colors.accent,
              ),
              const SizedBox(width: 14),
              _Count(
                label: tr('Lernen'),
                value: data.learningCount,
                tone: colors.danger,
              ),
              const SizedBox(width: 14),
              _Count(
                label: tr('Fällig'),
                value: data.dueCount,
                tone: colors.success,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Heute erledigt'),
                  style: TextStyle(fontSize: 13, color: colors.muted),
                ),
              ),
              Text(
                tr('{done} von {goal}', {
                  'done': data.doneToday,
                  'goal': data.goal,
                }),
                style: const TextStyle(fontSize: 13, fontFeatures: _tabular),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: data.goal == 0 ? 0 : data.doneToday / data.goal,
            minHeight: 8,
            borderRadius: BorderRadius.circular(999),
            color: colors.accent,
            backgroundColor: colors.track,
            semanticsLabel: tr('Tagesfortschritt'),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: open == 0 ? null : onStart,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radiusControl),
              ),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(open == 0 ? tr('Alles erledigt') : tr('Lernen starten')),
                if (open > 0) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: colors.onAccent.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$open',
                      style: const TextStyle(
                        fontSize: 13,
                        fontFeatures: _tabular,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value, required this.tone});

  final String label;
  final int value;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: value == 0 ? colors.muted : tone,
            fontFeatures: _tabular,
          ),
        ),
        Text(label, style: TextStyle(fontSize: 12, color: colors.muted)),
      ],
    );
  }
}
