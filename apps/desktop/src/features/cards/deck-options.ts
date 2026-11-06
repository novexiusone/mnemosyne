import { deckPath } from "@/features/decks/library-model";
import type { Deck, DeckFolder } from "@/lib/types";

const NO_DECKS_VALUE = "no-decks";

/** Select options for the decks; without any, one disabled entry says so instead of an empty list. */
export function deckOptions(decks: Deck[], folders: DeckFolder[], emptyLabel: string) {
  if (!decks.length) return [{ value: NO_DECKS_VALUE, label: emptyLabel, disabled: true }];
  return decks.map((deck) => ({ value: deck.id, label: deckPath(deck, folders) }));
}
