import { isTauri } from "@tauri-apps/api/core";
import { WebviewWindow } from "@tauri-apps/api/webviewWindow";
import { CARD_WINDOW_DECK_EVENT } from "@/lib/window-events";

const WINDOW_LABEL = "new-card";

let opening: Promise<void> | null = null;

function cardWindowUrl(deckId?: string) {
  return deckId ? `/card-window?deckId=${encodeURIComponent(deckId)}` : "/card-window";
}

/** Opens the add-card window, or brings it forward if it is already open, on `deckId` if given. */
export function openCardWindow(deckId?: string): Promise<void> {
  if (!isTauri()) {
    window.location.assign(cardWindowUrl(deckId));
    return Promise.resolve();
  }
  opening ??= showWindow(deckId)
    .catch(() => window.location.assign(cardWindowUrl(deckId)))
    .finally(() => {
      opening = null;
    });
  return opening;
}

async function showWindow(deckId?: string) {
  const existing = await WebviewWindow.getByLabel(WINDOW_LABEL);
  if (existing) {
    if (deckId) await existing.emit(CARD_WINDOW_DECK_EVENT, deckId);
    await existing.unminimize();
    await existing.setFocus();
    return;
  }
  await new Promise<void>((resolve, reject) => {
    // The page translates the title once it knows the language.
    const created = new WebviewWindow(WINDOW_LABEL, {
      url: cardWindowUrl(deckId),
      title: "Mnemosyne",
      width: 760,
      height: 620,
      minWidth: 560,
      minHeight: 460,
      center: true,
      dragDropEnabled: false,
    });
    void created.once("tauri://created", () => resolve());
    void created.once("tauri://error", (event) => reject(new Error(String(event.payload))));
  });
}
