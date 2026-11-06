import { useEffect, useRef, useState } from "react";
import { useI18n } from "@/features/settings/i18n";
import { cn } from "@/lib/utils";

/** How long a click on the name waits for a second one before it opens the row. */
const DOUBLE_CLICK_MS = 220;

/** A row's name: a click opens the row like anywhere else on it, a double click renames in place. */
export function InlineName({
  name,
  emphasized,
  onOpen,
  onRename,
  onEditingChange,
}: {
  name: string;
  emphasized: boolean;
  onOpen: () => void;
  onRename: (name: string) => void;
  onEditingChange: (editing: boolean) => void;
}) {
  const { t } = useI18n();
  const [draft, setDraft] = useState<string | null>(null);
  const clickTimer = useRef(0);
  useEffect(() => () => window.clearTimeout(clickTimer.current), []);
  const textClass = cn("ml-1 min-w-0 text-[13px]", emphasized ? "font-medium" : "text-foreground");

  function finish(next: string | null) {
    setDraft(null);
    onEditingChange(false);
    const trimmed = next?.trim();
    if (trimmed && trimmed !== name) onRename(trimmed);
  }

  if (draft !== null)
    return (
      <input
        autoFocus
        aria-label={t("Name bearbeiten")}
        value={draft}
        size={Math.max(draft.length, 8)}
        onChange={(event) => setDraft(event.target.value)}
        onFocus={(event) => event.currentTarget.select()}
        onBlur={() => finish(draft)}
        onClick={(event) => event.stopPropagation()}
        onPointerDown={(event) => event.stopPropagation()}
        onKeyDown={(event) => {
          event.stopPropagation();
          if (event.key === "Enter") event.currentTarget.blur();
          if (event.key === "Escape") finish(null);
        }}
        className={cn(textClass, "max-w-full rounded-sm bg-surface px-1 ring-1 ring-border-strong")}
      />
    );

  return (
    <span
      className={cn(textClass, "truncate")}
      onClick={(event) => {
        event.stopPropagation();
        window.clearTimeout(clickTimer.current);
        clickTimer.current = window.setTimeout(onOpen, DOUBLE_CLICK_MS);
      }}
      onDoubleClick={(event) => {
        event.stopPropagation();
        window.clearTimeout(clickTimer.current);
        setDraft(name);
        onEditingChange(true);
      }}
    >
      {name}
    </span>
  );
}
