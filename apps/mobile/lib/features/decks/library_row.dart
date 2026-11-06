import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../mnemosyne_backend.dart';
import 'entity_icon.dart';
import 'icon_picker_sheet.dart';

const _tabular = [FontFeature.tabularFigures()];
const _countWidth = 34.0;
const _menuWidth = 36.0;
const _indent = 18.0;

/// The column titles above the list, lined up with the counts of every row.
class LibraryHeader extends StatelessWidget {
  const LibraryHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    Widget title(String label, Color tone) => SizedBox(
      width: _countWidth,
      child: Text(
        label,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.visible,
        softWrap: false,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: tone,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(right: _menuWidth, top: 6, bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          title(tr('Neu'), colors.accent),
          title(tr('Lernen'), colors.danger),
          title(tr('Fällig'), colors.success),
        ],
      ),
    );
  }
}

/// One folder or deck: a tap on the icon opens the picker, a tap on the row
/// opens it, and the menu or a long press shows its actions.
class LibraryRowTile extends StatelessWidget {
  const LibraryRowTile({
    super.key,
    required this.name,
    required this.detail,
    required this.icon,
    required this.kind,
    required this.depth,
    required this.newCount,
    required this.learningCount,
    required this.dueCount,
    required this.onTap,
    required this.onMenu,
    required this.onIconChanged,
    this.expanded,
    this.favorite = false,
  });

  final String name;
  final String detail;
  final String icon;
  final EntityKind kind;
  final int depth;
  final int newCount;
  final int learningCount;
  final int dueCount;
  final VoidCallback onTap;
  final VoidCallback onMenu;
  final ValueChanged<String> onIconChanged;

  /// Whether a folder is open; null for decks.
  final bool? expanded;
  final bool favorite;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final expanded = this.expanded;
    return InkWell(
      borderRadius: BorderRadius.circular(radiusControl),
      onTap: onTap,
      onLongPress: onMenu,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            SizedBox(width: depth * _indent),
            SizedBox(
              width: 20,
              child: expanded == null
                  ? null
                  : AnimatedRotation(
                      turns: expanded ? 0.25 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: colors.muted,
                      ),
                    ),
            ),
            IconButton(
              onPressed: () => showIconPicker(
                context,
                value: icon,
                kind: kind,
                onChanged: onIconChanged,
              ),
              tooltip: tr('Emoji oder Icon auswählen'),
              visualDensity: VisualDensity.compact,
              icon: EntityIcon(icon: icon, kind: kind),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (favorite) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: colors.warning,
                          semanticLabel: tr('Favorit'),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    style: TextStyle(fontSize: 12, color: colors.muted),
                  ),
                ],
              ),
            ),
            _Count(newCount, colors.accent, tr('neu')),
            _Count(learningCount, colors.danger, tr('lernen')),
            _Count(dueCount, colors.success, tr('fällig')),
            SizedBox(
              width: _menuWidth,
              child: IconButton(
                onPressed: onMenu,
                tooltip: tr('Aktionen für {name}', {'name': name}),
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.more_vert, size: 18, color: colors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.value, this.tone, this.label);

  final int value;
  final Color tone;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return SizedBox(
      width: _countWidth,
      child: Text(
        '$value',
        textAlign: TextAlign.center,
        semanticsLabel: '$value ${tr(label)}',
        style: TextStyle(
          fontSize: 14,
          fontWeight: value == 0 ? FontWeight.w400 : FontWeight.w600,
          color: value == 0 ? colors.muted : tone,
          fontFeatures: _tabular,
        ),
      ),
    );
  }
}

/// The cards in [decks], worded for the line under a name.
String cardCountLabel(Iterable<Deck> decks) {
  final count = decks.fold(0, (sum, deck) => sum + deck.totalCount);
  return '$count ${tr(count == 1 ? 'Karte' : 'Karten')}';
}
