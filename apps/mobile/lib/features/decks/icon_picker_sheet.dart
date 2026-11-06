import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../widgets/input_decoration.dart';
import 'entity_icon.dart';
import 'icon_catalog.dart';

const _columns = 8;

/// Lets the user pick an emoji or icon. [onChanged] gets every choice right
/// away, an empty string for "remove"; choosing a tile closes the sheet.
Future<void> showIconPicker(
  BuildContext context, {
  required String value,
  required EntityKind kind,
  required ValueChanged<String> onChanged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: MnemosyneColors.of(context).background,
  builder: (context) => _IconPicker(value: value, onChanged: onChanged),
);

/// Every word of [query] has to appear somewhere in [keywords].
bool matchesIconQuery(String keywords, String query) {
  final haystack = keywords.toLowerCase();
  return query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .every(haystack.contains);
}

class _IconPicker extends StatefulWidget {
  const _IconPicker({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_IconPicker> createState() => _IconPickerState();
}

class _IconPickerState extends State<_IconPicker> {
  late var _showIcons = widget.value.startsWith('lucide:');
  late var _value = widget.value;
  var _query = '';

  List<IconGroup> get _groups => [
    for (final group in _showIcons ? iconGroups : emojiGroups)
      if (group.items
              .where((item) => matchesIconQuery(item.keywords, _query))
              .toList(growable: false)
          case final items when items.isNotEmpty)
        IconGroup(group.label, items),
  ];

  void _pickRandom(List<IconGroup> groups) {
    final items = [for (final group in groups) ...group.items];
    if (items.isEmpty) return;
    final choice = items[Random().nextInt(items.length)].value;
    setState(() => _value = choice);
    widget.onChanged(choice);
  }

  void _finish(String value) {
    widget.onChanged(value);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    final groups = _groups;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.62,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _Tab(
                  label: 'Emoji',
                  active: !_showIcons,
                  onTap: () => setState(() => _showIcons = false),
                ),
                const SizedBox(width: 16),
                _Tab(
                  label: 'Icons',
                  active: _showIcons,
                  onTap: () => setState(() => _showIcons = true),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => _finish(''),
                  child: Text(
                    tr('Entfernen'),
                    style: TextStyle(color: colors.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    decoration: inputDecoration(context, hint: tr('Filtern …'))
                        .copyWith(
                          isDense: true,
                          prefixIcon: Icon(
                            Icons.search,
                            size: 18,
                            color: colors.muted,
                          ),
                        ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  onPressed: () => _pickRandom(groups),
                  tooltip: tr('Zufällig'),
                  icon: const Icon(Icons.shuffle, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: groups.isEmpty
                  ? Center(
                      child: Text(
                        tr('Nichts gefunden'),
                        style: TextStyle(color: colors.muted),
                      ),
                    )
                  : CustomScrollView(
                      slivers: [
                        for (final group in groups) ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                              child: Text(
                                tr(group.label),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: colors.muted,
                                ),
                              ),
                            ),
                          ),
                          SliverGrid.count(
                            crossAxisCount: _columns,
                            children: [
                              for (final item in group.items)
                                _Tile(
                                  value: item.value,
                                  selected: item.value == _value,
                                  onTap: () => _finish(item.value),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              width: 2,
              color: active ? colors.foreground : Colors.transparent,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: active ? colors.foreground : colors.muted,
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final String value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Material(
      color: selected ? colors.track : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Center(
          child: EntityIcon(icon: value, kind: EntityKind.deck, size: 22),
        ),
      ),
    );
  }
}
