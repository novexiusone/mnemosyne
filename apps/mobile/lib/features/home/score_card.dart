import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/surface.dart';
import 'score_ring.dart';

typedef ScoreLevel = ({String title, String message});

ScoreLevel levelFor(int score) {
  if (score >= 85) {
    return (
      title: 'Hervorragend',
      message: 'Dein Wissen sitzt. Bleib dran, damit es so bleibt.',
    );
  }
  if (score >= 70) {
    return (
      title: 'Gut in Form',
      message:
          'Dein Gedächtnis hält. Eine Runde heute bringt dich Richtung 85.',
    );
  }
  if (score >= 50) {
    return (
      title: 'Ausbaufähig',
      message: 'Ein paar Runden in Folge heben deinen Score spürbar.',
    );
  }
  return (
    title: 'Zeit zum Wiederholen',
    message: 'Fang mit den fälligen Karten an, sie bringen am meisten.',
  );
}

String _percent(double value) => '${(value * 100).round()} %';

class ScoreCard extends StatelessWidget {
  const ScoreCard({super.key, required this.score});

  final MemoryScore? score;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final score = this.score;
    final level = score == null ? null : levelFor(score.value);
    return Surface(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Dein Score'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: colors.muted,
                  ),
                ),
              ),
              if (score?.weeklyChange case final change?)
                _ChangeBadge(change: change),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              ScoreRing(value: score?.value),
              const SizedBox(width: 22),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(level?.title ?? 'Noch kein Score'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        level?.message ?? 'Lerne deine ersten Karten, dann erscheint hier dein Score.',
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (score != null) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                _Tile(label: tr('Gedächtnis'), value: _percent(score.memory)),
                const SizedBox(width: 8),
                _Tile(
                  label: tr('Pünktlich'),
                  value: _percent(score.punctuality),
                ),
                const SizedBox(width: 8),
                _Tile(
                  label: tr('Aktiv'),
                  value: '${score.activeDays}',
                  suffix: '/${score.windowDays}',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ChangeBadge extends StatelessWidget {
  const _ChangeBadge({required this.change});

  final int change;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final (foreground, background, icon, text) = switch (change) {
      > 0 => (
        colors.success,
        colors.successSoft,
        Icons.trending_up,
        '+$change',
      ),
      < 0 => (
        colors.danger,
        colors.dangerSoft,
        Icons.trending_down,
        '−${change.abs()}',
      ),
      _ => (colors.muted, colors.surface, Icons.trending_flat, '± 0'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 4),
          Text(
            tr('{change} diese Woche', {'change': text}),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, this.suffix});

  final String label;
  final String value;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(radiusControl),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                text: value,
                children: [
                  if (suffix case final suffix?)
                    TextSpan(
                      text: suffix,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: colors.muted,
                      ),
                    ),
                ],
              ),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
