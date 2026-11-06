import 'package:flutter/material.dart';

import 'icon_catalog.dart';

enum EntityKind { deck, folder }

/// Renders a stored deck or folder icon: `lucide:<Name>`, an emoji, or the
/// kind's default.
class EntityIcon extends StatelessWidget {
  const EntityIcon({
    super.key,
    required this.icon,
    required this.kind,
    this.size = 20,
  });

  final String icon;
  final EntityKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = kind == EntityKind.folder
        ? Icons.folder_outlined
        : Icons.layers_outlined;
    if (icon.isEmpty) return Icon(fallback, size: size);
    if (icon.startsWith('lucide:')) {
      return Icon(lucideIcons[icon.substring(7)] ?? fallback, size: size);
    }
    return Text(icon, style: TextStyle(fontSize: size, height: 1.1));
  }
}
