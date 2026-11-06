import { useEffect, useEffectEvent, useRef } from "react";
import { EditorState } from "@codemirror/state";
import { EditorView } from "@codemirror/view";
import { ImagePlus } from "lucide-react";
import { isImportableMedia } from "@/features/media/pick-media";
import { useMediaDrop } from "@/features/media/use-media-drop";
import { useI18n } from "@/features/settings/i18n";
import { cn } from "@/lib/utils";
import { insertMediaFiles, moveCursorToPointer } from "./insert-media-files";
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
  const pasteFiles = useEffectEvent((view: EditorView, files: FileList | undefined) => {
    const media = Array.from(files ?? []).filter(isImportableMedia);
    if (media.length) void insertMediaFiles(view, media, onError);
    return media.length > 0;
  });
  const { t } = useI18n();
  const { dropping, dragHandlers, onDrop } = useMediaDrop((files, event) => {
    const view = editor.current;
    if (!view) return;
    moveCursorToPointer(view, event);
    void insertMediaFiles(view, files, onError);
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
            paste: (event, current) => pasteFiles(current, event.clipboardData?.files),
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
      {/* The capture phase keeps a dropped file away from CodeMirror's own drop handling. */}
      <div className="relative min-w-0" {...dragHandlers} onDropCapture={onDrop}>
        <div
          ref={host}
          className={cn(
            "min-w-0",
            size === "lg"
              ? "text-xl leading-[1.45] font-medium [--field-min-height:4.5em]"
              : "text-base leading-normal text-secondary",
          )}
        />
        {dropping && (
          <div className="pointer-events-none absolute -inset-1.5 flex items-center justify-center gap-2 rounded-control border border-dashed border-border-strong bg-surface-hover text-[13px] font-medium text-foreground">
            <ImagePlus size={16} strokeWidth={1.75} aria-hidden="true" />
            {t("Bild oder Audio hier ablegen")}
          </div>
        )}
      </div>
    </div>
  );
}
