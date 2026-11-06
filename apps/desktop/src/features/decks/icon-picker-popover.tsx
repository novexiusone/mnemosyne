import { useMemo, useState, type ReactNode } from "react";
import { Search, SearchX, Shuffle } from "lucide-react";
import {
  Popover,
  PopoverClose,
  PopoverContent,
  PopoverTrigger,
} from "@/components/arc/popover/popover";
import { Button } from "@/components/arc/button/button";
import { Tooltip } from "@/components/arc/tooltip/tooltip";
import { EntityIcon } from "@/features/decks/entity-icon";
import {
  emojiGroups,
  lucideGroups,
  matchesQuery,
  type IconGroup,
} from "@/features/decks/icon-catalog";
import { useI18n } from "@/features/settings/i18n";
import { cn } from "@/lib/utils";

type Tile = { value: string; label: string; content: ReactNode };

/** The tile area shrinks in short windows so the tabs and the filter always stay on screen. */
const tileAreaHeight = "h-[min(15rem,calc(var(--radix-popover-content-available-height)-6.5rem))]";

function filterGroups<T extends { keywords: string }>(groups: IconGroup<T>[], query: string) {
  return groups
    .map((group) => ({
      ...group,
      items: group.items.filter((item) => matchesQuery(item.keywords, query)),
    }))
    .filter((group) => group.items.length);
}

export function IconPickerPopover({
  value,
  onChange,
  kind = "deck",
  trigger,
}: {
  value: string;
  onChange: (icon: string) => void;
  kind?: "deck" | "folder";
  /** A button that opens the picker; a small one with the current icon when omitted. */
  trigger?: ReactNode;
}) {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState("");
  const [tab, setTab] = useState(value.startsWith("lucide:") ? "icons" : "emoji");
  const { t } = useI18n();

  const emojis = useMemo(() => filterGroups(emojiGroups, query), [query]);
  const icons = useMemo(() => filterGroups(lucideGroups, query), [query]);
  const groups: IconGroup<Tile>[] =
    tab === "emoji"
      ? emojis.map((group) => ({
          label: group.label,
          items: group.items.map(({ emoji, keywords }) => ({
            value: emoji,
            label: t(keywords.split(" ")[0] ?? emoji),
            content: <span className="text-lg leading-none">{emoji}</span>,
          })),
        }))
      : icons.map((group) => ({
          label: group.label,
          items: group.items.map(({ name, Icon }) => ({
            value: `lucide:${name}`,
            label: name,
            content: <Icon size={17} strokeWidth={1.75} aria-hidden="true" />,
          })),
        }));

  function pickRandom() {
    const tiles = groups.flatMap((group) => group.items);
    const tile = tiles[Math.floor(Math.random() * tiles.length)];
    if (tile) onChange(tile.value);
  }

  function changeOpen(next: boolean) {
    setOpen(next);
    if (next) {
      setQuery("");
      setTab(value.startsWith("lucide:") ? "icons" : "emoji");
    }
  }

  return (
    <Popover open={open} onOpenChange={changeOpen}>
      <PopoverTrigger asChild>
        {trigger ?? (
          <Button
            type="button"
            variant="ghost"
            size="sm"
            aria-label={t("Emoji oder Icon auswählen")}
          >
            <EntityIcon icon={value} kind={kind} />
          </Button>
        )}
      </PopoverTrigger>
      <PopoverContent className="flex w-[368px] flex-col gap-2 p-2">
        <div className="flex items-center gap-3 px-1.5 pt-0.5 text-[13px]">
          <div role="tablist" aria-label={t("Icon-Typ")} className="flex gap-3">
            <PickerTab active={tab === "emoji"} onClick={() => setTab("emoji")}>
              Emoji
            </PickerTab>
            <PickerTab active={tab === "icons"} onClick={() => setTab("icons")}>
              {t("Icons")}
            </PickerTab>
          </div>
          <PopoverClose asChild>
            <button
              type="button"
              onClick={() => onChange("")}
              className="ml-auto text-muted transition-colors duration-(--duration-fast) hover:text-foreground"
            >
              {t("Entfernen")}
            </button>
          </PopoverClose>
        </div>
        <div className="flex items-center gap-1.5">
          <label className="flex h-8 min-w-0 flex-1 items-center gap-2 rounded-control border border-border-strong bg-surface px-2.5 text-muted">
            <Search size={14} strokeWidth={1.75} aria-hidden="true" />
            <input
              autoFocus
              aria-label={t("Emojis und Icons durchsuchen")}
              placeholder={t("Filtern …")}
              value={query}
              onChange={(event) => setQuery(event.target.value)}
              className="min-w-0 flex-1 bg-transparent text-[13px] text-foreground outline-none placeholder:text-muted"
            />
          </label>
          <Tooltip content={t("Zufällig")}>
            <button
              type="button"
              aria-label={t("Zufällig")}
              onClick={pickRandom}
              className="flex size-8 flex-none items-center justify-center rounded-control border border-border-strong text-muted transition-colors duration-(--duration-fast) hover:bg-surface-hover hover:text-foreground"
            >
              <Shuffle size={15} strokeWidth={1.75} aria-hidden="true" />
            </button>
          </Tooltip>
        </div>
        <TileGrid groups={groups} selected={value} onSelect={onChange} />
      </PopoverContent>
    </Popover>
  );
}

function PickerTab({
  active,
  onClick,
  children,
}: {
  active: boolean;
  onClick: () => void;
  children: ReactNode;
}) {
  return (
    <button
      type="button"
      role="tab"
      aria-selected={active}
      onClick={onClick}
      className={cn(
        "border-b-2 pb-0.5 font-medium transition-colors duration-(--duration-fast)",
        active
          ? "border-foreground text-foreground"
          : "border-transparent text-muted hover:text-foreground",
      )}
    >
      {children}
    </button>
  );
}

function TileGrid({
  groups,
  selected,
  onSelect,
}: {
  groups: IconGroup<Tile>[];
  selected: string;
  onSelect: (value: string) => void;
}) {
  const { t } = useI18n();
  if (!groups.length)
    return (
      <p
        className={cn(
          "flex flex-col items-center justify-center gap-2 text-[13px] text-muted",
          tileAreaHeight,
        )}
      >
        <SearchX size={20} strokeWidth={1.75} aria-hidden="true" />
        {t("Nichts gefunden")}
      </p>
    );
  return (
    <div className={cn("min-h-24 overflow-y-auto", tileAreaHeight)}>
      {groups.map((group) => (
        <section key={group.label} className="pb-1.5">
          <h3 className="sticky top-0 z-10 bg-surface-raised px-1 py-1 text-xs font-medium text-muted">
            {t(group.label)}
          </h3>
          <div className="grid grid-cols-12 gap-px">
            {group.items.map((tile) => (
              <PopoverClose asChild key={tile.value}>
                <button
                  type="button"
                  title={tile.label}
                  aria-label={tile.label}
                  aria-pressed={tile.value === selected}
                  onClick={() => onSelect(tile.value)}
                  className={cn(
                    "flex aspect-square items-center justify-center rounded-sm text-foreground transition-colors duration-(--duration-instant) hover:bg-surface-hover",
                    tile.value === selected && "bg-accent-subtle",
                  )}
                >
                  {tile.content}
                </button>
              </PopoverClose>
            ))}
          </div>
        </section>
      ))}
    </div>
  );
}
