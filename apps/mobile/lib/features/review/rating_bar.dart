import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import 'review_text.dart';

const ratingLabels = {
  Rating.again: 'Nochmal',
  Rating.hard: 'Schwer',
  Rating.good: 'Gut',
  Rating.easy: 'Einfach',
};

/// Each rating's color: red for failing, neutral for hard, green for good and
/// blue for easy.
Color ratingTone(MnemosyneColors colors, Rating rating) => switch (rating) {
  Rating.again => colors.danger,
  Rating.hard => colors.foreground,
  Rating.good => colors.success,
  Rating.easy => colors.accent,
};

/// The four ratings with how far away each would schedule the card.
class RatingBar extends StatelessWidget {
  const RatingBar({
    super.key,
    required this.intervalFor,
    required this.enabled,
    required this.onRate,
  });

  final double? Function(Rating) intervalFor;
  final bool enabled;
  final ValueChanged<Rating> onRate;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: tr('Wie gut wusstest du es?'),
      child: Row(
        children: [
          for (final (index, rating) in Rating.values.indexed) ...[
            if (index > 0) const SizedBox(width: 8),
            Expanded(
              child: _RatingButton(
                rating: rating,
                interval: intervalFor(rating),
                onPressed: enabled ? () => onRate(rating) : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RatingButton extends StatelessWidget {
  const _RatingButton({
    required this.rating,
    required this.interval,
    required this.onPressed,
  });

  final Rating rating;
  final double? interval;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tone = ratingTone(MnemosyneColors.of(context), rating);
    return Material(
      color: tone.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusControl),
        side: BorderSide(color: tone.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        splashColor: tone.withValues(alpha: 0.2),
        highlightColor: tone.withValues(alpha: 0.1),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  tr(ratingLabels[rating]!),
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: tone,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  switch (interval) {
                    final days? => formatInterval(days),
                    null => '…',
                  },
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: tone.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
