import { useEffect, useRef, useState, type DragEvent } from "react";
import type { Deck, DeckFolder } from "@/lib/types";
import { isInsideFolder } from "@/features/decks/library-model";
import type { LibraryActions } from "@/features/decks/use-library-actions";

type Dragged = { kind: "deck"; deck: Deck } | { kind: "folder"; folder: DeckFolder };

/** Where a row sits in the list; `nextId` is the sibling right after it, so "after" can become "before next". */
export type DropTarget =
  | { kind: "deck"; deck: Deck; nextId?: string }
  | { kind: "folder"; folder: DeckFolder; nextId?: string; open: boolean }
  | { kind: "root" };

export type DropHint = { id: string; edge: "before" | "after" | "inside" };

const EXPAND_DELAY_MS = 600;
/** The share of a folder row at each end that reorders; the middle drops inside it. */
const EDGE_SHARE = 0.3;
const targetId = (target: DropTarget) =>
  target.kind === "deck" ? target.deck.id : target.kind === "folder" ? target.folder.id : "root";

function edgeOf(event: DragEvent): "before" | "after" {
  const rect = event.currentTarget.getBoundingClientRect();
  return event.clientY < rect.top + rect.height / 2 ? "before" : "after";
}

function folderEdgeOf(event: DragEvent): DropHint["edge"] {
  const rect = event.currentTarget.getBoundingClientRect();
  const share = (event.clientY - rect.top) / rect.height;
  return share < EDGE_SHARE ? "before" : share > 1 - EDGE_SHARE ? "after" : "inside";
}

/**
 * Decks drop between decks or into a folder. Folders reorder at the edge of another folder, nest in
 * its middle and never land inside themselves. Hovering the middle of a closed folder opens it after a moment.
 */
export function useLibraryDrag({
  enabled,
  actions,
  onOpenFolder,
}: {
  enabled: boolean;
  actions: LibraryActions;
  onOpenFolder: (id: string) => void;
}) {
  const [dragged, setDragged] = useState<Dragged | null>(null);
  const [hint, setHint] = useState<DropHint | null>(null);
  const expandTimer = useRef(0);
  useEffect(() => () => window.clearTimeout(expandTimer.current), []);

  function end() {
    window.clearTimeout(expandTimer.current);
    setDragged(null);
    setHint(null);
  }

  function hintFor(event: DragEvent, target: DropTarget): DropHint | null {
    if (!dragged) return null;
    const id = targetId(target);
    if (dragged.kind === "folder") {
      if (target.kind === "root") return { id, edge: "inside" };
      if (target.kind !== "folder") return null;
      return isInsideFolder(target.folder.id, dragged.folder.id, actions.folders)
        ? null
        : { id, edge: folderEdgeOf(event) };
    }
    if (target.kind === "deck")
      return target.deck.id === dragged.deck.id ? null : { id, edge: edgeOf(event) };
    return { id, edge: "inside" };
  }

  function source(item: Dragged) {
    return {
      draggable: enabled,
      onDragStart: (event: DragEvent) => {
        event.stopPropagation();
        event.dataTransfer.effectAllowed = "move";
        event.dataTransfer.setData(
          "text/plain",
          item.kind === "deck" ? item.deck.name : item.folder.name,
        );
        setDragged(item);
      },
      onDragEnd: end,
    };
  }

  function target(target: DropTarget) {
    const id = targetId(target);
    return {
      onDragOver: (event: DragEvent) => {
        const next = hintFor(event, target);
        if (!next) return;
        event.preventDefault();
        event.stopPropagation();
        event.dataTransfer.dropEffect = "move";
        if (hint?.id === next.id && hint.edge === next.edge) return;
        setHint(next);
        window.clearTimeout(expandTimer.current);
        if (target.kind === "folder" && !target.open && next.edge === "inside")
          expandTimer.current = window.setTimeout(
            () => onOpenFolder(target.folder.id),
            EXPAND_DELAY_MS,
          );
      },
      onDragLeave: (event: DragEvent) => {
        if (event.currentTarget.contains(event.relatedTarget as Node | null)) return;
        setHint((current) => (current?.id === id ? null : current));
      },
      onDrop: (event: DragEvent) => {
        const next = hintFor(event, target);
        event.preventDefault();
        event.stopPropagation();
        if (dragged && next) drop(dragged, target, next.edge);
        end();
      },
    };
  }

  function drop(item: Dragged, target: DropTarget, edge: DropHint["edge"]) {
    if (item.kind === "folder") {
      if (target.kind === "root") actions.moveFolder(item.folder, null);
      if (target.kind !== "folder") return;
      if (edge === "inside") actions.moveFolder(item.folder, target.folder.id);
      else
        actions.moveFolder(
          item.folder,
          target.folder.parent_id,
          edge === "before" ? target.folder.id : target.nextId,
        );
      return;
    }
    if (target.kind === "deck")
      void actions.moveDeck(
        item.deck,
        target.deck.folder_id,
        edge === "before" ? target.deck.id : target.nextId,
      );
    else void actions.moveDeck(item.deck, target.kind === "folder" ? target.folder.id : null);
  }

  const draggingId = dragged && (dragged.kind === "deck" ? dragged.deck.id : dragged.folder.id);
  const draggingNested =
    dragged?.kind === "deck" ? dragged.deck.folder_id !== null : Boolean(dragged?.folder.parent_id);
  return { draggingId, draggingNested, hint, source, target };
}

type LibraryDrag = ReturnType<typeof useLibraryDrag>;
export type DragSourceProps = ReturnType<LibraryDrag["source"]>;
export type DropTargetProps = ReturnType<LibraryDrag["target"]>;
