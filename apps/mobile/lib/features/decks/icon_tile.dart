import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import 'entity_icon.dart';
import 'icon_picker_sheet.dart';

/// The icon field of the deck and folder forms, as tall as the text field
/// next to it; a tap opens the picker.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    required this.kind,
    required this.onChanged,
  });

  final String icon;
  final EntityKind kind;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = MnemosyneColors.of(context);
    return Tooltip(
      message: tr('Emoji oder Icon auswählen'),
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radiusControl),
        child: InkWell(
          borderRadius: BorderRadius.circular(radiusControl),
          onTap: () => showIconPicker(
            context,
            value: icon,
            kind: kind,
            onChanged: onChanged,
          ),
          child: SizedBox.square(
            dimension: 52,
            child: Center(
              child: EntityIcon(icon: icon, kind: kind, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}
