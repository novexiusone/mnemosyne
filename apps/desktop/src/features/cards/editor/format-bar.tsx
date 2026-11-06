import { useState } from "react";
import type { EditorView } from "@codemirror/view";
import { Baseline, Code, Highlighter, ImagePlus, List, Sigma } from "lucide-react";
import { errorMessage } from "@/lib/tauri";
import { pickMedia } from "@/features/media/pick-media";
import { useI18n } from "@/features/settings/i18n";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/arc/popover/popover";
import { ClozeButton, ColorSwatches, TextStyleButtons, ToolButton } from "./format-controls";
import { insertMedia, toggleList, toggleWrap } from "./format-commands";

function Divider() {
  return <span className="mx-1 h-[18px] w-px bg-border" />;
}

/** The toolbar in the card. It formats whichever card side was focused last. */
export function FormatBar({
  editor,
  withCloze,
  onError,
}: {
  editor: EditorView | null;
  withCloze: boolean;
  onError: (message: string) => void;
}) {
  const { t } = useI18n();
  const [colorsOpen, setColorsOpen] = useState(false);

  async function addMedia() {
    if (!editor) return;
    try {
      const media = await pickMedia("all");
      if (media) insertMedia(editor, media.filename);
    } catch (reason) {
      onError(errorMessage(reason));
    }
  }

  return (
    <div
      role="toolbar"
      aria-label={t("Formatierung")}
      className="flex min-w-0 flex-1 flex-wrap items-center gap-px"
    >
      <TextStyleButtons editor={editor} />
      <Divider />
      <Popover open={colorsOpen} onOpenChange={setColorsOpen}>
        <PopoverTrigger asChild>
          <button
            type="button"
            title={t("Textfarbe")}
            aria-label={t("Textfarbe")}
            disabled={!editor}
            onMouseDown={(event) => event.preventDefault()}
            className="flex h-8 min-w-8 items-center justify-center rounded-control text-secondary transition-colors hover:bg-surface-hover hover:text-foreground disabled:opacity-40"
          >
            <Baseline size={16} strokeWidth={2} aria-hidden="true" />
          </button>
        </PopoverTrigger>
        <PopoverContent onOpenAutoFocus={(event) => event.preventDefault()}>
          <div className="flex items-center gap-0.5">
            <ColorSwatches editor={editor} />
          </div>
        </PopoverContent>
      </Popover>
      <ToolButton
        label={t("Markieren")}
        disabled={!editor}
        onPress={() => editor && toggleWrap(editor, "<mark>", "</mark>")}
      >
        <Highlighter size={16} strokeWidth={1.75} aria-hidden="true" />
      </ToolButton>
      <Divider />
      <ToolButton
        label={t("Liste")}
        disabled={!editor}
        onPress={() => editor && toggleList(editor)}
      >
        <List size={16} strokeWidth={1.75} aria-hidden="true" />
      </ToolButton>
      <ToolButton
        label={t("Code")}
        disabled={!editor}
        onPress={() => editor && toggleWrap(editor, "`")}
      >
        <Code size={16} strokeWidth={1.75} aria-hidden="true" />
      </ToolButton>
      <ToolButton
        label={t("Formel")}
        disabled={!editor}
        onPress={() => editor && toggleWrap(editor, "$")}
      >
        <Sigma size={16} strokeWidth={1.75} aria-hidden="true" />
      </ToolButton>
      <ToolButton
        label={t("Bild oder Medium einfügen")}
        disabled={!editor}
        onPress={() => void addMedia()}
      >
        <ImagePlus size={16} strokeWidth={1.75} aria-hidden="true" />
      </ToolButton>
      {withCloze && (
        <>
          <Divider />
          <ClozeButton editor={editor} />
        </>
      )}
    </div>
  );
}
