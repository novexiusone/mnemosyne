import type { Deck, DeckFolder } from "@/lib/types";

/** A folder with its subfolders and its own decks. */
export type LibraryNode = {
  folder: DeckFolder;
  decks: Deck[];
  /** Its own decks and those of all subfolders, whatever a search shows. */
  allDecks: Deck[];
  children: LibraryNode[];
};

export type Library = { nodes: LibraryNode[]; loose: Deck[] };

/** The list API puts favorites first; the library shows the order people arranged themselves. */
function byPosition(a: Deck, b: Deck) {
  return a.position - b.position || a.name.localeCompare(b.name);
}

/**
 * Folders whose name matches keep all their decks; otherwise a folder only shows the decks that match,
 * and disappears when neither it nor a subfolder has any.
 */
export function buildLibrary(decks: Deck[], folders: DeckFolder[], query: string): Library {
  const needle = query.trim().toLowerCase();
  const matches = (name: string) => !needle || name.toLowerCase().includes(needle);
  const sorted = [...decks].sort(byPosition);
  const known = new Set(folders.map((folder) => folder.id));
  const nodesBelow = (parentId: string | null): LibraryNode[] =>
    folders
      .filter(
        (folder) =>
          (folder.parent_id && known.has(folder.parent_id) ? folder.parent_id : null) === parentId,
      )
      .flatMap((folder) => {
        const children = nodesBelow(folder.id);
        const own = sorted.filter((deck) => deck.folder_id === folder.id);
        const shown = matches(folder.name) ? own : own.filter((deck) => matches(deck.name));
        if (needle && !shown.length && !children.length && !matches(folder.name)) return [];
        return [
          {
            folder,
            decks: shown,
            allDecks: [...own, ...children.flatMap((child) => child.allDecks)],
            children,
          },
        ];
      });
  return {
    nodes: nodesBelow(null),
    loose: sorted.filter((deck) => deck.folder_id === null && matches(deck.name)),
  };
}

/** The folder's name with its ancestors, for choosing among folders in a flat list. */
export function folderPath(folder: DeckFolder, folders: DeckFolder[]): string {
  const parent = folders.find((item) => item.id === folder.parent_id);
  return parent ? `${folderPath(parent, folders)} / ${folder.name}` : folder.name;
}

const DECK_PATH_SEGMENTS = 3;

/** Where a deck lives, such as `Englisch/Vocabulary/a1`; deeper paths drop their topmost folders. */
export function deckPath(deck: Deck, folders: DeckFolder[]): string {
  const segments = [deck.name];
  let folder = folders.find((item) => item.id === deck.folder_id);
  while (folder && segments.length < DECK_PATH_SEGMENTS) {
    segments.unshift(folder.name);
    const parentId = folder.parent_id;
    folder = folders.find((item) => item.id === parentId);
  }
  return segments.join("/");
}

/** Whether `id` is `folderId` itself or one of its subfolders. */
export function isInsideFolder(
  id: string | null,
  folderId: string,
  folders: DeckFolder[],
): boolean {
  if (!id) return false;
  if (id === folderId) return true;
  const parent = folders.find((folder) => folder.id === id)?.parent_id ?? null;
  return isInsideFolder(parent, folderId, folders);
}

/** Moves `id` in front of `beforeId`, or to the end when `beforeId` is missing or unknown. */
export function moveBefore(ids: string[], id: string, beforeId?: string): string[] {
  const next = ids.filter((item) => item !== id);
  const index = beforeId ? next.indexOf(beforeId) : -1;
  next.splice(index < 0 ? next.length : index, 0, id);
  return next;
}

export function deckTotals(decks: Deck[]) {
  return decks.reduce(
    (sum, deck) => ({
      new_count: sum.new_count + deck.new_count,
      learning_count: sum.learning_count + deck.learning_count,
      due_count: sum.due_count + deck.due_count,
    }),
    { new_count: 0, learning_count: 0, due_count: 0 },
  );
}
