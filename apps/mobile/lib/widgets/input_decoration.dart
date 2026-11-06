import 'package:flutter/material.dart';

import '../app/theme.dart';

/// The outlined field look shared by the app's text inputs.
InputDecoration inputDecoration(BuildContext context, {String? hint}) {
  final colors = MnemosyneColors.of(context);
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(radiusControl),
    borderSide: BorderSide(color: color),
  );
  return InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: colors.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    enabledBorder: border(colors.border),
    focusedBorder: border(colors.accent),
    border: border(colors.border),
  );
}
