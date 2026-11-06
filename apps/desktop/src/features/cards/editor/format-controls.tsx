import type { EditorView } from "@codemirror/view";
import { Bold, Brackets, Italic, Strikethrough, Underline } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { cn } from "@/lib/utils";
import { addCloze, setColor, toggleWrap } from "./format-commands";

const TEXT_COLORS = [
  { value: "red", label: "Rot" },
  { value: "blue", label: "Blau" },
  { value: "green", label: "Grün" },
  { value: "yellow", label: "Gelb" },
];

const TEXT_STYLES = [
  { label: "Fett", icon: Bold, open: "**", close: "**" },
  { label: "Kursiv", icon: Italic, open: "*", close: "*" },
  { label: "Unterstrichen", icon: Underline, open: "<u>", close: "</u>" },
  { label: "Durchgestrichen", icon: Strikethrough, open: "~~", close: "~~" },
];

export function ToolButton({
  label,
  disabled = false,
  onPress,
  className,
  children,
}: {
  label: string;
  disabled?: boolean;
  onPress: () => void;
  className?: string;
  children: React.ReactNode;
}) {
  return (
    <button
      type="button"
      title={label}
      aria-label={label}
      disabled={disabled}
      // Keeps the text selection, which a press would otherwise clear.
      onMouseDown={(event) => event.preventDefault()}
      onClick={onPress}
      className={cn(
        "flex h-8 min-w-8 items-center justify-center gap-1.5 rounded-control text-secondary transition-colors hover:bg-surface-hover hover:text-foreground disabled:pointer-events-none disabled:opacity-40",
        className,
      )}
    >
      {children}
    </button>
  );
}

export function TextStyleButtons({ editor }: { editor: EditorView | null }) {
  const { t } = useI18n();
  return (
    <>
      {TEXT_STYLES.map(({ label, icon: Icon, open, close }) => (
        <ToolButton
          key={label}
          label={t(label)}
          disabled={!editor}
          onPress={() => editor && toggleWrap(editor, open, close)}
        >
          <Icon size={16} strokeWidth={2} aria-hidden="true" />
        </ToolButton>
      ))}
    </>
  );
}

export function ColorSwatches({ editor }: { editor: EditorView | null }) {
  const { t } = useI18n();
  return (
    <>
      <ToolButton
        label={t("Standardfarbe")}
        disabled={!editor}
        onPress={() => editor && setColor(editor, null)}
      >
        <span className="block size-[18px] rounded-full border bg-foreground" />
      </ToolButton>
      {TEXT_COLORS.map(({ value, label }) => (
        <ToolButton
          key={value}
          label={t(label)}
          disabled={!editor}
          onPress={() => editor && setColor(editor, value)}
        >
          <span className="block size-[18px] rounded-full border" data-color-swatch={value} />
        </ToolButton>
      ))}
    </>
  );
}

export function ClozeButton({ editor }: { editor: EditorView | null }) {
  const { t } = useI18n();
  return (
    <ToolButton
      label={t("Markiertes Wort zur Lücke machen")}
      disabled={!editor}
      onPress={() => editor && addCloze(editor)}
      className="px-2.5 text-[13px] font-semibold"
    >
      <Brackets size={15} strokeWidth={1.75} aria-hidden="true" />
      {t("Lücke")}
    </ToolButton>
  );
}
