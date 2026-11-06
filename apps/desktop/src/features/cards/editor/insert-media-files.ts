import type { EditorView } from "@codemirror/view";
import { importMediaFile, isImportableMedia } from "@/features/media/pick-media";
import { errorMessage } from "@/lib/tauri";
import { insertMedia } from "./format-commands";

export function moveCursorToPointer(view: EditorView, point: { clientX: number; clientY: number }) {
  const position = view.posAtCoords({ x: point.clientX, y: point.clientY }, false);
  view.dispatch({ selection: { anchor: position } });
}

/** One after the other, so several files land in the order they were dropped. */
export async function insertMediaFiles(
  view: EditorView,
  files: File[],
  onError: (message: string) => void,
) {
  const media = files.filter(isImportableMedia);
  if (media.length < files.length) onError("Nur Bilder, Audio und Video lassen sich einfügen.");
  for (const file of media) {
    try {
      insertMedia(view, (await importMediaFile(file)).filename);
    } catch (reason) {
      onError(errorMessage(reason));
    }
  }
}
