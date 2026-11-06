import 'package:flutter/services.dart';

import '../../mnemosyne_backend.dart';

/// Wraps the selection (or inserts an empty gap at the cursor) as the next
/// cloze number, `{{cN::…}}`, and places the cursor inside the new gap.
TextEditingValue insertClozeGap(TextEditingValue value) {
  final text = value.text;
  final selection = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: text.length);
  final existing = clozeIndices(text);
  final number = existing.isEmpty ? 1 : existing.last + 1;
  final selected = selection.textInside(text);
  final opening = '{{c$number::';
  final gap = '$opening$selected}}';
  final updated = selection.textBefore(text) + gap + selection.textAfter(text);
  final cursor = selection.start + opening.length + selected.length;
  return TextEditingValue(
    text: updated,
    selection: TextSelection.collapsed(offset: cursor),
  );
}
