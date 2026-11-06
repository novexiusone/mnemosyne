import { defaultKeymap, history, historyKeymap } from "@codemirror/commands";
import { markdown, markdownLanguage } from "@codemirror/lang-markdown";
import { HighlightStyle, syntaxHighlighting } from "@codemirror/language";
import {
  Decoration,
  EditorView,
  keymap,
  MatchDecorator,
  placeholder,
  ViewPlugin,
  type DecorationSet,
  type ViewUpdate,
} from "@codemirror/view";
import { tags } from "@lezer/highlight";
import { toggleWrap } from "./format-commands";

/** The text keeps its Markdown markers; they only step back so the content stays readable. */
const markdownStyle = HighlightStyle.define([
  { tag: tags.strong, fontWeight: "700" },
  { tag: tags.emphasis, fontStyle: "italic" },
  { tag: tags.strikethrough, textDecoration: "line-through" },
  { tag: tags.heading, fontWeight: "600" },
  { tag: tags.monospace, fontFamily: "var(--font-mono)", fontSize: "0.85em" },
  { tag: tags.link, color: "var(--accent)" },
  {
    tag: [
      tags.processingInstruction,
      tags.contentSeparator,
      tags.labelName,
      tags.string,
      tags.url,
      tags.tagName,
      tags.angleBracket,
      tags.attributeName,
      tags.attributeValue,
    ],
    color: "var(--text-muted)",
  },
]);

const fieldTheme = EditorView.theme({
  "&": { background: "transparent" },
  "&.cm-focused": { outline: "none" },
  ".cm-scroller": { fontFamily: "inherit", lineHeight: "inherit", overflow: "visible" },
  ".cm-content": {
    minHeight: "var(--field-min-height, 2em)",
    padding: "0",
    caretColor: "var(--foreground)",
  },
  ".cm-line": { padding: "0" },
  ".cm-placeholder": { color: "var(--text-muted)", fontWeight: "400" },
  ".cm-cloze": { borderRadius: "5px", background: "var(--accent-subtle)" },
});

const clozeMatcher = new MatchDecorator({
  regexp: /\{\{c\d+::.*?\}\}/g,
  decoration: Decoration.mark({ class: "cm-cloze" }),
});

const clozeHighlight = ViewPlugin.fromClass(
  class {
    decorations: DecorationSet;
    constructor(view: EditorView) {
      this.decorations = clozeMatcher.createDeco(view);
    }
    update(update: ViewUpdate) {
      this.decorations = clozeMatcher.updateDeco(update, this.decorations);
    }
  },
  { decorations: (plugin) => plugin.decorations },
);

const formatKeymap = keymap.of([
  { key: "Mod-b", run: (view) => toggleWrap(view, "**") },
  { key: "Mod-i", run: (view) => toggleWrap(view, "*") },
  { key: "Mod-u", run: (view) => toggleWrap(view, "<u>", "</u>") },
]);

export function markdownExtensions(label: string, placeholderText: string) {
  return [
    formatKeymap,
    history(),
    keymap.of([...defaultKeymap, ...historyKeymap]),
    markdown({ base: markdownLanguage }),
    syntaxHighlighting(markdownStyle),
    clozeHighlight,
    fieldTheme,
    placeholder(placeholderText),
    EditorView.lineWrapping,
    EditorView.contentAttributes.of({ "aria-label": label }),
  ];
}
