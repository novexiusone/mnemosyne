import { useRef, useState, type KeyboardEvent } from "react";
import { useNavigate } from "react-router-dom";
import { AnimatePresence } from "motion/react";
import { ArrowUpFromLine, Star } from "lucide-react";
import type { DeckFolder } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { motionTokens } from "@/components/arc/motion-tokens";
import { deckTotals, type Library } from "@/features/decks/library-model";
import type { LibraryActions } from "@/features/decks/use-library-actions";
import { useLibraryDrag } from "@/features/decks/use-library-drag";
import { visibleRows, type TreeRow as Row } from "@/features/decks/tree-rows";
import { LIBRARY_COLUMNS, rowIndent } from "@/features/decks/library-layout";
import { LibraryRow, LibraryRowShell } from "@/features/decks/library-row";
import { DeckRowActions, FolderRowActions, RowIcon } from "@/features/decks/row-actions";
import { cn } from "@/lib/utils";

type FocusableRow = Extract<Row, { kind: "folder" | "deck" }>;

function CardCount({ count }: { count: number }) {
  const { t } = useI18n();
  return <>{t(count === 1 ? "{count} Karte" : "{count} Karten", { count })}</>;
}

/** Folders and decks in one list. A deck opens on click, a folder folds, and the icon opens its picker. */
export function LibraryTable({
  library,
  folders,
  actions,
  reorderable,
  isOpen,
  setOpen,
}: {
  library: Library;
  folders: DeckFolder[];
  actions: LibraryActions;
  reorderable: boolean;
  isOpen: (id: string) => boolean;
  setOpen: (id: string, open: boolean) => void;
}) {
  const { t } = useI18n();
  const navigate = useNavigate();
  const [focusedId, setFocusedId] = useState<string | null>(null);
  /** The folder that opened last; its children fade in one after another. */
  const [openedId, setOpenedId] = useState<string | null>(null);
  const refs = useRef(new Map<string, HTMLDivElement>());
  const drag = useLibraryDrag({
    enabled: reorderable,
    actions,
    onOpenFolder: (id) => open(id, true),
  });

  const rows = visibleRows(library, isOpen);
  const focusable = rows.filter(
    (row): row is FocusableRow => row.kind === "folder" || row.kind === "deck",
  );
  const focusableId = focusable.some((row) => row.id === focusedId)
    ? focusedId
    : (focusable[0]?.id ?? null);
  const openedIndex = rows.findIndex((row) => row.id === openedId);

  function open(id: string, next: boolean) {
    if (next) setOpenedId(id);
    setOpen(id, next);
  }

  function focus(id: string) {
    setFocusedId(id);
    const row = refs.current.get(id);
    if (row) row.focus();
    else requestAnimationFrame(() => refs.current.get(id)?.focus());
  }

  function activate(row: FocusableRow) {
    setFocusedId(row.id);
    if (row.kind === "folder") open(row.id, !row.open);
    else navigate(`/decks/${row.deck.id}`);
  }

  function onKeyDown(event: KeyboardEvent<HTMLDivElement>, row: FocusableRow) {
    const index = focusable.findIndex((item) => item.id === row.id);
    const moveTo = (target?: FocusableRow) => {
      event.preventDefault();
      if (target) focus(target.id);
    };
    if (event.key === "ArrowDown") return moveTo(focusable[index + 1]);
    if (event.key === "ArrowUp") return moveTo(focusable[index - 1]);
    if (event.key === "Home") return moveTo(focusable[0]);
    if (event.key === "End") return moveTo(focusable.at(-1));
    if (event.key === "ArrowRight" && row.kind === "folder") {
      event.preventDefault();
      if (!row.open) open(row.id, true);
      else if (focusable[index + 1]) focus(focusable[index + 1]!.id);
      return;
    }
    if (event.key === "ArrowLeft") {
      event.preventDefault();
      if (row.kind === "folder" && row.open) open(row.id, false);
      else if (row.parentId) focus(row.parentId);
      return;
    }
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      activate(row);
    }
  }

  function renderRow(row: Row, index: number) {
    const delay =
      openedIndex >= 0 && index > openedIndex
        ? Math.min(index - openedIndex - 1, 7) * motionTokens.stagger.item
        : 0;
    if (row.kind === "empty")
      return (
        <LibraryRowShell key={row.id} delay={delay}>
          <div
            {...drag.target({ kind: "folder", folder: row.folder, open: true })}
            className={cn(
              "mt-0.5 flex h-10 items-center pl-9 text-xs text-muted",
              drag.hint?.id === row.folder.id && "text-accent",
            )}
            style={{ marginLeft: rowIndent(row.depth) }}
          >
            {t("Leer – zieh ein Deck hierher.")}
          </div>
        </LibraryRowShell>
      );
    const common = {
      id: row.id,
      depth: row.depth,
      focusable: focusableId === row.id,
      dragging: drag.draggingId === row.id,
      hint: drag.hint,
      rowRef: (element: HTMLDivElement | null) => {
        if (element) refs.current.set(row.id, element);
        else refs.current.delete(row.id);
      },
      onActivate: () => activate(row),
      onKeyDown: (event: KeyboardEvent<HTMLDivElement>) => onKeyDown(event, row),
      onFocus: () => setFocusedId(row.id),
    };
    const position = { first: row.first, last: row.last, reorderable };
    return (
      <LibraryRowShell key={row.id} delay={delay}>
        {row.kind === "folder" ? (
          <LibraryRow
            {...common}
            name={row.folder.name}
            onRename={(name) => actions.renameFolder(row.folder, name)}
            detail={
              <CardCount count={row.decks.reduce((sum, deck) => sum + deck.total_count, 0)} />
            }
            icon={
              <RowIcon
                icon={row.folder.icon}
                kind="folder"
                onChange={(icon) => actions.changeFolderIcon(row.folder, icon)}
              />
            }
            counts={deckTotals(row.decks)}
            disclosure={{ expanded: row.open }}
            receiving={drag.hint?.id === row.id && drag.hint.edge === "inside"}
            dragProps={drag.source({ kind: "folder", folder: row.folder })}
            dropProps={drag.target({
              kind: "folder",
              folder: row.folder,
              open: row.open,
              nextId: row.nextId,
            })}
            actions={
              <FolderRowActions
                folder={row.folder}
                folders={folders}
                actions={actions}
                position={position}
              />
            }
          />
        ) : (
          <LibraryRow
            {...common}
            name={row.deck.name}
            onRename={(name) => actions.renameDeck(row.deck, name)}
            detail={
              <>
                {row.deck.favorite && (
                  <Star
                    size={12}
                    strokeWidth={1.75}
                    className="fill-warning text-warning"
                    aria-label={t("Favorit")}
                  />
                )}
                <CardCount count={row.deck.total_count} />
              </>
            }
            icon={
              <RowIcon
                icon={row.deck.icon}
                kind="deck"
                onChange={(icon) => actions.changeDeckIcon(row.deck, icon)}
              />
            }
            counts={row.deck}
            receiving={false}
            dragProps={drag.source({ kind: "deck", deck: row.deck })}
            dropProps={drag.target({ kind: "deck", deck: row.deck, nextId: row.nextId })}
            actions={
              <DeckRowActions
                deck={row.deck}
                folders={folders}
                actions={actions}
                position={position}
              />
            }
          />
        )}
      </LibraryRowShell>
    );
  }

  return (
    <div className="w-full min-w-0 rounded-panel bg-background px-2 pt-1 pb-2">
      <div
        aria-hidden="true"
        className={cn(LIBRARY_COLUMNS, "h-9 pr-1 text-xs font-medium text-muted")}
      >
        <span className="pl-9">{t("Name")}</span>
        <span className="text-center text-info">{t("Neu")}</span>
        <span className="text-center text-danger">{t("Lernen")}</span>
        <span className="text-center text-success">{t("Fällig")}</span>
      </div>
      <div role="tree" aria-label={t("Decks und Ordner")}>
        <AnimatePresence initial={false} mode="sync">
          {rows.map(renderRow)}
        </AnimatePresence>
      </div>
      {drag.draggingNested && (
        <div
          {...drag.target({ kind: "root" })}
          className={cn(
            "mt-1 flex h-9 items-center gap-2 rounded-control bg-surface-muted px-3 text-xs text-muted",
            drag.hint?.id === "root" && "bg-accent-subtle text-accent",
          )}
        >
          <ArrowUpFromLine size={14} strokeWidth={1.75} aria-hidden="true" />
          {t("Hier ablegen, um es aus dem Ordner zu nehmen.")}
        </div>
      )}
    </div>
  );
}
