import { useId, useRef, useState, type KeyboardEvent } from "react";
import { Check, ChevronDown, Search } from "lucide-react";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/arc/popover/popover";
import { useI18n } from "@/features/settings/i18n";
import { cn } from "@/lib/utils";

export type FolderOption = { value: string; label: string };

/** A folder select you can type into: opening it focuses a filter, and typing on the closed field opens it too. */
export function FolderPicker({
  label,
  value,
  options,
  onChange,
}: {
  label: string;
  value: string;
  options: FolderOption[];
  onChange: (value: string) => void;
}) {
  const { t } = useI18n();
  const id = useId();
  const listRef = useRef<HTMLDivElement>(null);
  const filterRef = useRef<HTMLInputElement>(null);
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState("");
  const [activeIndex, setActiveIndex] = useState(0);
  const needle = query.trim().toLowerCase();
  const matches = options.filter((option) => option.label.toLowerCase().includes(needle));
  const selected = options.find((option) => option.value === value);

  function changeOpen(next: boolean, initialQuery = "") {
    setOpen(next);
    setQuery(initialQuery);
    setActiveIndex(0);
  }

  function choose(option: FolderOption) {
    onChange(option.value);
    changeOpen(false);
  }

  function moveTo(index: number) {
    setActiveIndex(index);
    listRef.current?.children[index]?.scrollIntoView({ block: "nearest" });
  }

  function onFilterKeyDown(event: KeyboardEvent<HTMLInputElement>) {
    if (event.key === "ArrowDown" && matches.length) {
      event.preventDefault();
      moveTo((activeIndex + 1) % matches.length);
    }
    if (event.key === "ArrowUp" && matches.length) {
      event.preventDefault();
      moveTo((activeIndex - 1 + matches.length) % matches.length);
    }
    if (event.key === "Enter") {
      // The field sits in the dialog's form, which would otherwise submit.
      event.preventDefault();
      const match = matches[activeIndex];
      if (match) choose(match);
    }
  }

  return (
    <div className="flex min-w-0 flex-col gap-2">
      <label htmlFor={id} className="text-sm font-medium">
        {label}
      </label>
      <Popover open={open} onOpenChange={(next) => changeOpen(next)}>
        <PopoverTrigger asChild>
          <button
            id={id}
            type="button"
            onKeyDown={(event) => {
              if (event.key.length === 1 && event.key !== " " && !event.metaKey && !event.ctrlKey) {
                event.preventDefault();
                changeOpen(true, event.key);
              }
            }}
            className="flex h-9 w-full min-w-0 items-center justify-between gap-2 rounded-control border border-border-strong bg-surface px-3 text-left text-sm transition-colors duration-(--duration-fast) hover:bg-surface-muted data-[state=open]:bg-surface-muted"
          >
            <span className="min-w-0 truncate">{selected?.label}</span>
            <ChevronDown
              size={16}
              strokeWidth={1.75}
              className="flex-none text-muted"
              aria-hidden="true"
            />
          </button>
        </PopoverTrigger>
        <PopoverContent
          className="flex w-[max(var(--radix-popover-trigger-width),16rem)] flex-col gap-1 p-1.5"
          // Radix would select the filter on focus, and the next key would replace a typed first letter.
          onOpenAutoFocus={(event) => {
            event.preventDefault();
            const end = filterRef.current?.value.length ?? 0;
            filterRef.current?.focus();
            filterRef.current?.setSelectionRange(end, end);
          }}
          onCloseAutoFocus={(event) => {
            event.preventDefault();
            document.getElementById(id)?.focus();
          }}
        >
          <div className="flex h-8 items-center gap-2 rounded-control px-2 text-muted">
            <Search size={14} strokeWidth={1.75} aria-hidden="true" />
            <input
              ref={filterRef}
              role="combobox"
              aria-expanded
              aria-controls={`${id}-list`}
              aria-activedescendant={matches[activeIndex] ? `${id}-${activeIndex}` : undefined}
              aria-label={t("Ordner suchen")}
              placeholder={t("Ordner suchen …")}
              value={query}
              onChange={(event) => {
                setQuery(event.target.value);
                setActiveIndex(0);
              }}
              onKeyDown={onFilterKeyDown}
              className="min-w-0 flex-1 bg-transparent text-[13px] text-foreground outline-none placeholder:text-muted"
            />
          </div>
          <div
            ref={listRef}
            id={`${id}-list`}
            role="listbox"
            aria-label={label}
            className="max-h-52 overflow-y-auto"
          >
            {matches.map((option, index) => (
              <button
                key={option.value}
                id={`${id}-${index}`}
                type="button"
                role="option"
                tabIndex={-1}
                aria-selected={option.value === value}
                onClick={() => choose(option)}
                onPointerMove={() => setActiveIndex(index)}
                className={cn(
                  "flex h-8 w-full items-center justify-between gap-2 rounded-sm px-2 text-left text-[13px]",
                  index === activeIndex && "bg-surface-hover",
                )}
              >
                <span className="min-w-0 truncate">{option.label}</span>
                {option.value === value && (
                  <Check size={14} strokeWidth={1.75} className="flex-none" aria-hidden="true" />
                )}
              </button>
            ))}
          </div>
          {!matches.length && (
            <p className="px-2 py-1.5 text-[13px] text-muted">{t("Nichts gefunden")}</p>
          )}
        </PopoverContent>
      </Popover>
    </div>
  );
}
