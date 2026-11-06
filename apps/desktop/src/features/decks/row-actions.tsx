import { useState, type ReactNode, type SyntheticEvent } from "react";
import { useNavigate } from "react-router-dom";
import {
  ArrowDown,
  ArrowUp,
  ArrowUpFromLine,
  FolderPlus,
  Pencil,
  Play,
  Plus,
  Star,
  Trash2,
} from "lucide-react";
import { api, notifyDataChanged } from "@/lib/tauri";
import type { Deck, DeckFolder } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { EntityIcon } from "@/features/decks/entity-icon";
import { DeckDialog } from "@/features/decks/deck-dialog";
import { FolderDialog } from "@/features/decks/folder-dialog";
import { IconPickerPopover } from "@/features/decks/icon-picker-popover";
import { RowMenu } from "@/features/decks/row-menu";
import { folderPath, isInsideFolder } from "@/features/decks/library-model";
import type { LibraryActions } from "@/features/decks/use-library-actions";
import { ConfirmDialog } from "@/components/confirm-dialog";
import { Tooltip } from "@/components/arc/tooltip/tooltip";

type Position = { first: boolean; last: boolean; reorderable: boolean };

const stop = (event: SyntheticEvent) => event.stopPropagation();
const iconSize = { size: 15, strokeWidth: 1.75, "aria-hidden": true } as const;

/** Keeps clicks, keys and pointers inside it, and in the dialogs it portals, from reaching the row. */
function Contained({ className, children }: { className?: string; children: ReactNode }) {
  return (
    <span
      onClick={stop}
      onKeyDown={stop}
      onPointerDown={stop}
      className={className}
      draggable={false}
    >
      {children}
    </span>
  );
}

/** The row's icon: one click opens the emoji and icon picker and a choice saves right away. */
export function RowIcon({
  icon,
  kind,
  onChange,
}: {
  icon: string;
  kind: "deck" | "folder";
  onChange: (icon: string) => void;
}) {
  const { t } = useI18n();
  return (
    <Contained className="flex flex-none">
      <IconPickerPopover
        value={icon}
        kind={kind}
        onChange={onChange}
        trigger={
          <button
            type="button"
            tabIndex={-1}
            title={t("Emoji oder Icon auswählen")}
            aria-label={t("Emoji oder Icon auswählen")}
            className="flex size-7 items-center justify-center rounded-control text-secondary transition-colors duration-(--duration-fast) hover:bg-surface-muted hover:text-foreground"
          >
            <EntityIcon icon={icon} kind={kind} />
          </button>
        }
      />
    </Contained>
  );
}

function ActionsCell({ children }: { children: ReactNode }) {
  return (
    <Contained className="flex items-center justify-end gap-0.5 opacity-0 transition-opacity duration-(--duration-fast) group-focus-within:opacity-100 group-hover:opacity-100 has-[[data-state=open]]:opacity-100">
      {children}
    </Contained>
  );
}

export function DeckRowActions({
  deck,
  folders,
  actions,
  position,
}: {
  deck: Deck;
  folders: DeckFolder[];
  actions: LibraryActions;
  position: Position;
}) {
  const { t } = useI18n();
  const navigate = useNavigate();
  const [editing, setEditing] = useState(false);
  const [confirmingDelete, setConfirmingDelete] = useState(false);
  const studyable = deck.new_count + deck.learning_count + deck.due_count > 0;
  const destinations = [
    ...folders
      .filter((folder) => folder.id !== deck.folder_id)
      .map((folder) => ({
        label: folderPath(folder, folders),
        icon: <EntityIcon icon={folder.icon} kind="folder" />,
        onSelect: () => void actions.moveDeck(deck, folder.id),
      })),
    ...(deck.folder_id === null
      ? []
      : [
          {
            label: t("Aus dem Ordner nehmen"),
            icon: <ArrowUpFromLine {...iconSize} />,
            onSelect: () => void actions.moveDeck(deck, null),
          },
        ]),
  ].map((item, index) => ({
    ...item,
    disabled: actions.busy,
    ...(index === 0 && { separatorBefore: true, groupLabel: t("Verschieben nach") }),
  }));

  return (
    <ActionsCell>
      {studyable && (
        <Tooltip content={t("{name} lernen", { name: deck.name })}>
          <button
            type="button"
            tabIndex={-1}
            aria-label={t("{name} lernen", { name: deck.name })}
            onClick={() => navigate(`/review/${deck.id}`)}
            className="inline-flex size-7 items-center justify-center rounded-control text-muted transition-colors hover:bg-surface-muted hover:text-foreground"
          >
            <Play {...iconSize} />
          </button>
        </Tooltip>
      )}
      <RowMenu
        label={t("Aktionen für {name}", { name: deck.name })}
        items={[
          {
            label: t("Bearbeiten"),
            icon: <Pencil {...iconSize} />,
            onSelect: () => setEditing(true),
          },
          {
            label: t(deck.favorite ? "Favorit entfernen" : "Als Favorit markieren"),
            icon: <Star {...iconSize} />,
            onSelect: () => actions.toggleFavorite(deck),
          },
          {
            label: t("Nach oben verschieben"),
            icon: <ArrowUp {...iconSize} />,
            disabled: !position.reorderable || position.first,
            separatorBefore: true,
            onSelect: () => actions.shiftDeck(deck, -1),
          },
          {
            label: t("Nach unten verschieben"),
            icon: <ArrowDown {...iconSize} />,
            disabled: !position.reorderable || position.last,
            onSelect: () => actions.shiftDeck(deck, 1),
          },
          ...destinations,
          {
            label: t("Deck löschen"),
            icon: <Trash2 {...iconSize} />,
            destructive: true,
            separatorBefore: true,
            onSelect: () => setConfirmingDelete(true),
          },
        ]}
      />
      {editing && <DeckDialog deck={deck} open onOpenChange={setEditing} />}
      <ConfirmDialog
        open={confirmingDelete}
        onOpenChange={setConfirmingDelete}
        title={t("Deck löschen?")}
        description={t(
          "„{name}“ und seine Karten werden aus den Lernlisten entfernt. Der Lernverlauf bleibt erhalten.",
          { name: deck.name },
        )}
        onConfirm={async () => {
          await api.deleteDeck(deck.id);
          notifyDataChanged();
        }}
      />
    </ActionsCell>
  );
}

export function FolderRowActions({
  folder,
  folders,
  actions,
  position,
}: {
  folder: DeckFolder;
  folders: DeckFolder[];
  actions: LibraryActions;
  position: Position;
}) {
  const { t } = useI18n();
  const [dialog, setDialog] = useState<"edit" | "subfolder" | "deck" | null>(null);
  const [confirmingDelete, setConfirmingDelete] = useState(false);
  const destinations = [
    ...folders
      .filter(
        (item) => item.id !== folder.parent_id && !isInsideFolder(item.id, folder.id, folders),
      )
      .map((item) => ({
        label: folderPath(item, folders),
        icon: <EntityIcon icon={item.icon} kind="folder" />,
        onSelect: () => actions.moveFolder(folder, item.id),
      })),
    ...(folder.parent_id === null
      ? []
      : [
          {
            label: t("Aus dem Ordner nehmen"),
            icon: <ArrowUpFromLine {...iconSize} />,
            onSelect: () => actions.moveFolder(folder, null),
          },
        ]),
  ].map((item, index) => ({
    ...item,
    disabled: actions.busy,
    ...(index === 0 && { separatorBefore: true, groupLabel: t("Verschieben nach") }),
  }));
  return (
    <ActionsCell>
      <Tooltip content={t("Neues Deck in diesem Ordner")}>
        <button
          type="button"
          tabIndex={-1}
          aria-label={t("Neues Deck in diesem Ordner")}
          onClick={() => setDialog("deck")}
          className="inline-flex size-7 items-center justify-center rounded-control text-muted transition-colors hover:bg-surface-muted hover:text-foreground"
        >
          <Plus {...iconSize} />
        </button>
      </Tooltip>
      <RowMenu
        label={t("Aktionen für {name}", { name: folder.name })}
        items={[
          {
            label: t("Bearbeiten"),
            icon: <Pencil {...iconSize} />,
            onSelect: () => setDialog("edit"),
          },
          {
            label: t("Unterordner erstellen"),
            icon: <FolderPlus {...iconSize} />,
            onSelect: () => setDialog("subfolder"),
          },
          {
            label: t("Nach oben verschieben"),
            icon: <ArrowUp {...iconSize} />,
            disabled: !position.reorderable || position.first,
            separatorBefore: true,
            onSelect: () => actions.shiftFolder(folder, -1),
          },
          {
            label: t("Nach unten verschieben"),
            icon: <ArrowDown {...iconSize} />,
            disabled: !position.reorderable || position.last,
            onSelect: () => actions.shiftFolder(folder, 1),
          },
          ...destinations,
          {
            label: t("Ordner löschen"),
            icon: <Trash2 {...iconSize} />,
            destructive: true,
            separatorBefore: true,
            onSelect: () => setConfirmingDelete(true),
          },
        ]}
      />
      {dialog === "edit" && <FolderDialog folder={folder} onClose={() => setDialog(null)} />}
      {dialog === "subfolder" && (
        <FolderDialog parentId={folder.id} onClose={() => setDialog(null)} />
      )}
      {dialog === "deck" && (
        <DeckDialog
          defaultFolderId={folder.id}
          open
          onOpenChange={(open) => !open && setDialog(null)}
        />
      )}
      <ConfirmDialog
        open={confirmingDelete}
        onOpenChange={setConfirmingDelete}
        title={t("Ordner löschen?")}
        description={t("Decks und Unterordner bleiben erhalten und rücken eine Ebene nach oben.")}
        onConfirm={async () => {
          await api.deleteFolder(folder.id);
          notifyDataChanged();
        }}
      />
    </ActionsCell>
  );
}
