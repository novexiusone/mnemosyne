import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';

const _tabular = [FontFeature.tabularFigures()];

class DeckTile extends StatelessWidget {
  const DeckTile({super.key, required this.deck, required this.onTap});

  final Deck deck;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final initial = deck.name.isEmpty ? '?' : deck.name.characters.first;
    return Material(
      color: colors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusControl),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  initial.toUpperCase(),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: colors.accent,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            deck.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (deck.favorite) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: colors.warning,
                            semanticLabel: 'Favorit',
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${deck.totalCount} ${deck.totalCount == 1 ? 'Karte' : 'Karten'}',
                      style: TextStyle(fontSize: 13, color: colors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _Counts(deck: deck),
            ],
          ),
        ),
      ),
    );
  }
}

class _Counts extends StatelessWidget {
  const _Counts({required this.deck});

  final Deck deck;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    Widget count(int value, Color tone, String label) => SizedBox(
      width: 30,
      child: Text(
        '$value',
        textAlign: TextAlign.end,
        semanticsLabel: '$value $label',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: value == 0 ? colors.muted : tone,
          fontFeatures: _tabular,
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        count(deck.newCount, colors.accent, 'neu'),
        count(deck.learningCount, colors.danger, 'lernen'),
        count(deck.dueCount, colors.success, 'fällig'),
      ],
    );
  }
}
