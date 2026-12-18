import { isTauri } from "@tauri-apps/api/core";
import { emit, listen } from "@tauri-apps/api/event";
import { getCurrentWindow } from "@tauri-apps/api/window";

const DATA_CHANGED = "mnemosyne:data-changed";
/** Emitted by the backend when an MCP client changed the library. */
const MCP_LIBRARY_CHANGED = "library-changed";

/** Tells an open add-card window which deck the user wants to add to. */
export const CARD_WINDOW_DECK_EVENT = "mnemosyne:card-window-deck";

export function dispatchDataChanged() {
  window.dispatchEvent(new Event(DATA_CHANGED));
}

/** Tells the app's other windows that their lists are stale. */
export function broadcastDataChanged() {
  if (!isTauri()) return;
  void emit(DATA_CHANGED, getCurrentWindow().label).catch(() => undefined);
}

/**
 * Turns another window's change into a change in this one, so lists reload and the main window's
 * sync loop picks it up. It only dispatches locally, which is what keeps windows from echoing.
 */
export function relayDataChangesFromOtherWindows() {
  if (!isTauri()) return () => undefined;
  const ownLabel = getCurrentWindow().label;
  const stopListening = listen<string>(DATA_CHANGED, ({ payload: source }) => {
    if (source !== ownLabel) dispatchDataChanged();
  });
  const stopListeningToMcp = listen(MCP_LIBRARY_CHANGED, dispatchDataChanged);
  return () => {
    void stopListening.then((stop) => stop());
    void stopListeningToMcp.then((stop) => stop());
  };
}
