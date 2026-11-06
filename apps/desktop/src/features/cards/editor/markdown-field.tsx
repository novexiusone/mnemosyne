import { useEffect, useEffectEvent, useRef } from "react";
import { EditorState } from "@codemirror/state";
import { EditorView } from "@codemirror/view";
import { importPastedImage, isPastableImage } from "@/features/media/pick-media";
import { errorMessage } from "@/lib/tauri";
import { cn } from "@/lib/utils";
import { insertMedia } from "./format-commands";
import { markdownExtensions } from "./markdown-setup";

/** A card side edited as Markdown source: `**bold**` keeps its stars and the preview shows the result. */
export function MarkdownField({
  label,
  value,
  onChange,
  placeholder,
  size = "lg",
  primary = false,
  onFocusEditor,
  onError,
}: {
  label: string;
  value: string;
  onChange: (markdown: string) => void;
  placeholder: string;
  size?: "lg" | "md";
  /** The side the shared format bar acts on until another one is focused. */
  primary?: boolean;
  onFocusEditor?: (editor: EditorView) => void;
  onError: (message: string) => void;
}) {
  const host = useRef<HTMLDivElement>(null);
  const editor = useRef<EditorView | null>(null);
  const emitted = useRef(value);

  const emitChange = useEffectEvent((markdown: string) => {
    emitted.current = markdown;
    onChange(markdown);
  });
  const emitFocus = useEffectEvent((view: EditorView) => onFocusEditor?.(view));
  const importFiles = useEffectEvent((view: EditorView, files: FileList | null | undefined) => {
    const images = Array.from(files ?? []).filter(isPastableImage);
    for (const file of images) {
      importPastedImage(file)
        .then((media) => insertMedia(view, media.filename))
        .catch((reason) => onError(errorMessage(reason)));
    }
    return images.length > 0;
  });
  const initial = useRef({ value, label, placeholder, primary });

  useEffect(() => {
    const { value: doc, label: name, placeholder: hint, primary: isPrimary } = initial.current;
    const view = new EditorView({
      parent: host.current!,
      state: EditorState.create({
        doc,
        extensions: [
          markdownExtensions(name, hint),
          EditorView.updateListener.of((update) => {
            if (update.docChanged) emitChange(update.state.doc.toString());
            if (update.focusChanged && update.view.hasFocus) emitFocus(update.view);
          }),
          EditorView.domEventHandlers({
            paste: (event, current) => importFiles(current, event.clipboardData?.files),
            drop: (event, current) => importFiles(current, event.dataTransfer?.files),
          }),
        ],
      }),
    });
    editor.current = view;
    if (isPrimary) emitFocus(view);
    return () => view.destroy();
  }, []);

  useEffect(() => {
    const view = editor.current;
    if (!view || value === emitted.current) return;
    emitted.current = value;
    view.dispatch({ changes: { from: 0, to: view.state.doc.length, insert: value } });
  }, [value]);

  return (
    <div className="flex flex-col gap-2.5">
      <span className="text-xs font-medium text-muted">{label}</span>
      <div
        ref={host}
        className={cn(
          "min-w-0",
          size === "lg"
            ? "text-xl leading-[1.45] font-medium [--field-min-height:4.5em]"
            : "text-base leading-normal text-secondary",
        )}
      />
    </div>
  );
}
