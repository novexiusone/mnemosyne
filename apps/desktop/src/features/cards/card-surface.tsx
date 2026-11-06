import { useState } from "react";
import type { EditorView } from "@codemirror/view";
import { useMediaDrop } from "@/features/media/use-media-drop";
import { useI18n } from "@/features/settings/i18n";
import { cn } from "@/lib/utils";
import { CardFields } from "./card-fields";
import { CardPreview, PreviewHeader } from "./card-preview";
import { FormatBar } from "./editor/format-bar";
import { insertMediaFiles } from "./editor/insert-media-files";
import type { NoteFields } from "./use-note-form";
import { ViewToggle, type CardView } from "./view-toggle";

/** The card itself: format bar and fields, or a preview of the resulting cards. Remount it per card type. */
export function CardSurface({
  fields,
  update,
  indices,
  view,
  onViewChange,
  activeEditor,
  onFocusEditor,
  onError,
  className,
}: {
  fields: NoteFields;
  update: (patch: Partial<NoteFields>) => void;
  indices: number[];
  view: CardView;
  onViewChange: (view: CardView) => void;
  activeEditor: EditorView | null;
  onFocusEditor: (editor: EditorView) => void;
  onError: (message: string) => void;
  className?: string;
}) {
  const { t } = useI18n();
  const [position, setPosition] = useState(0);
  const editing = view === "edit";
  const previewPosition = Math.min(position, Math.max(indices.length - 1, 0));
  // A file dropped beside the fields goes to the side edited last.
  const { dragHandlers, onDrop } = useMediaDrop((files) => {
    if (editing && activeEditor) void insertMediaFiles(activeEditor, files, onError);
  });

  return (
    <article
      {...dragHandlers}
      onDrop={onDrop}
      className={cn(
        "flex min-h-[400px] flex-col rounded-panel border bg-surface shadow-[var(--shadow-raised)]",
        className,
      )}
    >
      <div className="flex items-center gap-2 pl-3.5 pr-3 pt-2.5">
        {!editing ? (
          <PreviewHeader
            position={previewPosition}
            count={indices.length}
            onMove={(step) =>
              setPosition((previewPosition + step + indices.length) % indices.length)
            }
          />
        ) : fields.kind === "image_occlusion" ? (
          <div className="flex-1" />
        ) : (
          <FormatBar editor={activeEditor} withCloze={fields.kind === "cloze"} onError={onError} />
        )}
        <ViewToggle
          value={view}
          onChange={(next) => {
            setPosition(0);
            onViewChange(next);
          }}
        />
      </div>
      {editing ? (
        <div className="flex flex-1 flex-col gap-[18px] px-[34px] pb-[26px] pt-5">
          <CardFields
            fields={fields}
            update={update}
            onFocusEditor={onFocusEditor}
            onError={onError}
          />
        </div>
      ) : indices.length ? (
        <CardPreview
          key={`${fields.kind}-${indices[previewPosition]}`}
          fields={fields}
          cardIndex={indices[previewPosition]}
        />
      ) : (
        <p className="flex flex-1 items-center justify-center p-8 text-[13px] text-muted">
          {t("Füge zuerst eine Lücke oder einen Bereich hinzu.")}
        </p>
      )}
    </article>
  );
}
