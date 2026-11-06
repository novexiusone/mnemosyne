import { useState } from "react";
import { api, errorMessage, notifyDataChanged } from "@/lib/tauri";
import type { Deck, DeckFolder, DeckInput } from "@/lib/types";
import { isInsideFolder, moveBefore } from "@/features/decks/library-model";

/** Persists moves and reorders of decks and folders; every change reloads the library afterwards. */
/** The fields `updateDeck` expects, so one change does not reset the others. */
export function deckInput(deck: Deck, patch: Partial<DeckInput> = {}): DeckInput {
  return {
    name: deck.name,
    description: deck.description,
    favorite: deck.favorite,
    new_cards_per_day: deck.new_cards_per_day,
    folder_id: deck.folder_id,
    icon: deck.icon,
    ...patch,
  };
}

export function useLibraryActions(decks: Deck[], folders: DeckFolder[]) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function persist(action: () => Promise<unknown>) {
    setBusy(true);
    setError("");
    try {
      await action();
      notifyDataChanged();
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  const siblingIds = (folderId: string | null) =>
    decks
      .filter((deck) => deck.folder_id === folderId)
      .sort((a, b) => a.position - b.position)
      .map((deck) => deck.id);

  function moveDeck(deck: Deck, folderId: string | null, beforeId?: string) {
    if (beforeId === deck.id) return Promise.resolve();
    return persist(async () => {
      if (deck.folder_id !== folderId) {
        await api.updateDeck(deck.id, deckInput(deck, { folder_id: folderId }));
        await api.reorderDecks(
          deck.folder_id,
          siblingIds(deck.folder_id).filter((id) => id !== deck.id),
        );
      }
      await api.reorderDecks(folderId, moveBefore(siblingIds(folderId), deck.id, beforeId));
    });
  }

  function shiftDeck(deck: Deck, direction: -1 | 1) {
    const ids = siblingIds(deck.folder_id);
    const index = ids.indexOf(deck.id);
    const target = index + direction;
    if (target < 0 || target >= ids.length) return;
    void moveDeck(deck, deck.folder_id, ids[direction < 0 ? target : target + 1]);
  }

  const folderSiblingIds = (parentId: string | null) =>
    folders.filter((folder) => folder.parent_id === parentId).map((folder) => folder.id);

  /** Places a folder below `parentId`, in front of `beforeId`. */
  function moveFolder(folder: DeckFolder, parentId: string | null, beforeId?: string) {
    if (beforeId === folder.id || isInsideFolder(parentId, folder.id, folders)) return;
    void persist(async () => {
      if (folder.parent_id !== parentId) await api.moveFolder(folder.id, parentId);
      await api.reorderFolders(moveBefore(folderSiblingIds(parentId), folder.id, beforeId));
    });
  }

  function shiftFolder(folder: DeckFolder, direction: -1 | 1) {
    const ids = folderSiblingIds(folder.parent_id);
    const target = ids.indexOf(folder.id) + direction;
    if (target < 0 || target >= ids.length) return;
    moveFolder(folder, folder.parent_id, ids[direction < 0 ? target : target + 1]);
  }

  function changeFolderIcon(folder: DeckFolder, icon: string) {
    void persist(() => api.updateFolder(folder.id, { name: folder.name, icon }));
  }

  function renameFolder(folder: DeckFolder, name: string) {
    void persist(() => api.updateFolder(folder.id, { name, icon: folder.icon }));
  }

  function renameDeck(deck: Deck, name: string) {
    void persist(() => api.updateDeck(deck.id, deckInput(deck, { name })));
  }

  function changeDeckIcon(deck: Deck, icon: string) {
    void persist(() => api.updateDeck(deck.id, deckInput(deck, { icon })));
  }

  function toggleFavorite(deck: Deck) {
    void persist(() => api.updateDeck(deck.id, deckInput(deck, { favorite: !deck.favorite })));
  }

  return {
    busy,
    error,
    folders,
    moveDeck,
    shiftDeck,
    moveFolder,
    shiftFolder,
    changeFolderIcon,
    changeDeckIcon,
    renameFolder,
    renameDeck,
    toggleFavorite,
  };
}

export type LibraryActions = ReturnType<typeof useLibraryActions>;
