import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import '../../widgets/surface.dart';
import 'rating_bar.dart';

/// Closes a session: what was rated how, or that nothing was due at all.
class SessionSummary extends StatelessWidget {
  const SessionSummary({
    super.key,
    required this.results,
    required this.onCheckAgain,
    required this.onClose,
  });

  final Map<Rating, int> results;
  final VoidCallback onCheckAgain;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final reviewed = results.values.fold(0, (sum, count) => sum + count);
    return Surface(
      floating: true,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(Icons.check, size: 28, color: colors.success),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            reviewed > 0 ? tr('Für heute geschafft') : tr('Alles erledigt'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            reviewed > 0
                ? tr(
                    'Deine nächsten Karten erscheinen, sobald sie fällig sind.',
                  )
                : tr(
                    'Gerade sind keine Karten fällig. Vielleicht ist auch das '
                    'Tageslimit für neue Karten erreicht.',
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.4, color: colors.muted),
          ),
          if (reviewed > 0) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                for (final (index, rating) in Rating.values.indexed) ...[
                  if (index > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: colors.background,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '${results[rating] ?? 0}',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: ratingTone(colors, rating),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            ratingLabels[rating]!,
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            softWrap: false,
                            style: TextStyle(fontSize: 12, color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(onPressed: onClose, child: Text(tr('Fertig'))),
          const SizedBox(height: 4),
          TextButton(onPressed: onCheckAgain, child: Text(tr('Erneut prüfen'))),
        ],
      ),
    );
  }
}
