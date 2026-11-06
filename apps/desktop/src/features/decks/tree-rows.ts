import type { Deck, DeckFolder } from "@/lib/types";
import type { Library, LibraryNode } from "@/features/decks/library-model";

/** One visible line of the library tree; `nextId` is the following sibling, used for "drop after". */
export type TreeRow =
  | {
      kind: "folder";
      id: string;
      folder: DeckFolder;
      decks: Deck[];
      depth: number;
      parentId?: string;
      open: boolean;
      nextId?: string;
      first: boolean;
      last: boolean;
    }
  | {
      kind: "deck";
      id: string;
      deck: Deck;
      depth: number;
      parentId?: string;
      nextId?: string;
      first: boolean;
      last: boolean;
    }
  | { kind: "empty"; id: string; folder: DeckFolder; depth: number };

function deckRows(decks: Deck[], depth: number, parentId?: string): TreeRow[] {
  return decks.map((deck, index) => ({
    kind: "deck",
    id: deck.id,
    deck,
    depth,
    parentId,
    nextId: decks[index + 1]?.id,
    first: index === 0,
    last: index === decks.length - 1,
  }));
}

export function visibleRows(library: Library, isOpen: (folderId: string) => boolean): TreeRow[] {
  const folderRows = (nodes: LibraryNode[], depth: number, parentId?: string): TreeRow[] =>
    nodes.flatMap((node, index) => {
      const { folder, decks, allDecks, children } = node;
      const open = isOpen(folder.id);
      const header: TreeRow = {
        kind: "folder",
        id: folder.id,
        folder,
        decks: allDecks,
        depth,
        parentId,
        open,
        nextId: nodes[index + 1]?.folder.id,
        first: index === 0,
        last: index === nodes.length - 1,
      };
      if (!open) return [header];
      const inner: TreeRow[] = [
        ...folderRows(children, depth + 1, folder.id),
        ...deckRows(decks, depth + 1, folder.id),
      ];
      return inner.length
        ? [header, ...inner]
        : [header, { kind: "empty", id: `empty:${folder.id}`, folder, depth: depth + 1 }];
    });
  return [...folderRows(library.nodes, 1), ...deckRows(library.loose, 1)];
}
