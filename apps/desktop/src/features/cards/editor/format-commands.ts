import { EditorSelection } from "@codemirror/state";
import type { EditorView } from "@codemirror/view";

const COLOR_OPENING = /<span data-color="\w+">$/;
const COLOR_CLOSING = "</span>";
const DEFAULT_IMAGE_WIDTH = 60;

/** `**word**` also ends in a single star, so italic counts as present only on an odd number of them. */
function endsWithMarker(text: string, marker: string) {
  if (!text.endsWith(marker)) return false;
  if (marker !== "*") return true;
  const stars = /\*+$/.exec(text)?.[0].length ?? 0;
  return stars % 2 === 1;
}

/** Wraps the selection in the markers, or removes them when they already surround it. */
export function toggleWrap(view: EditorView, open: string, close = open) {
  const { doc } = view.state;
  view.dispatch(
    view.state.changeByRange((range) => {
      const before = doc.sliceString(Math.max(0, range.from - open.length - 2), range.from);
      const after = doc.sliceString(range.to, range.to + close.length);
      if (endsWithMarker(before, open) && after === close) {
        return {
          changes: [
            { from: range.from - open.length, to: range.from },
            { from: range.to, to: range.to + close.length },
          ],
          range: EditorSelection.range(range.from - open.length, range.to - open.length),
        };
      }
      return {
        changes: [
          { from: range.from, insert: open },
          { from: range.to, insert: close },
        ],
        range: EditorSelection.range(range.from + open.length, range.to + open.length),
      };
    }),
  );
  view.focus();
  return true;
}

/** Sets the text colour of the selection; no value leaves it in the default colour. */
export function setColor(view: EditorView, value: string | null) {
  const { doc, selection } = view.state;
  const { from, to } = selection.main;
  const opening = COLOR_OPENING.exec(doc.sliceString(Math.max(0, from - 40), from))?.[0];
  if (opening && doc.sliceString(to, to + COLOR_CLOSING.length) === COLOR_CLOSING) {
    view.dispatch({
      changes: [
        { from: from - opening.length, to: from },
        { from: to, to: to + COLOR_CLOSING.length },
      ],
      selection: EditorSelection.range(from - opening.length, to - opening.length),
    });
  }
  if (value) toggleWrap(view, `<span data-color="${value}">`, COLOR_CLOSING);
  view.focus();
}

/** Turns the selected lines into a bullet list, or back into plain lines. */
export function toggleList(view: EditorView) {
  const { doc, selection } = view.state;
  const first = doc.lineAt(selection.main.from).number;
  const last = doc.lineAt(selection.main.to).number;
  const lines = Array.from({ length: last - first + 1 }, (_, index) => doc.line(first + index));
  const listed = lines.every((line) => line.text.startsWith("- "));
  view.dispatch({
    changes: lines.map((line) =>
      listed ? { from: line.from, to: line.from + 2 } : { from: line.from, insert: "- " },
    ),
  });
  view.focus();
}

/** Wraps the selection in the next free cloze number. */
export function addCloze(view: EditorView) {
  const used = [...view.state.doc.toString().matchAll(/\{\{c(\d+)::/g)].map(([, index]) =>
    Number(index),
  );
  toggleWrap(view, `{{c${Math.max(0, ...used) + 1}::`, "}}");
}

export function insertMedia(view: EditorView, filename: string) {
  const isImage = /\.(png|jpe?g|gif|webp|svg)$/i.test(filename);
  const title = isImage ? ` "width=${DEFAULT_IMAGE_WIDTH}"` : "";
  const { from } = view.state.selection.main;
  const atLineStart = view.state.doc.lineAt(from).from === from;
  view.dispatch(
    view.state.replaceSelection(`${atLineStart ? "" : "\n\n"}![](${filename}${title})\n`),
    { userEvent: "input", scrollIntoView: true },
  );
  view.focus();
}
