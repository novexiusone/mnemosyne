import { useEffect, useEffectEvent, useState, type RefObject } from "react";
import { useNavigate, useSearchParams } from "react-router-dom";
import { isTauri } from "@tauri-apps/api/core";
import { getCurrentWindow } from "@tauri-apps/api/window";
import type { EditorView } from "@codemirror/view";
import { useData } from "@/hooks/use-data";
import { api } from "@/lib/tauri";
import { CARD_WINDOW_DECK_EVENT } from "@/lib/window-events";
import { useI18n } from "@/features/settings/i18n";
import { useNoteForm } from "./use-note-form";
import type { CardView } from "./view-toggle";

const FEEDBACK_MS = 2400;

function focusFirstOpenField(container: HTMLElement | null) {
  requestAnimationFrame(() => {
    const editors = container?.querySelectorAll<HTMLElement>('[contenteditable="true"]') ?? [];
    Array.from(editors)
      .find((editor) => editor.offsetParent !== null)
      ?.focus();
  });
}

/** Behavior of the add-card window: adding in a row, its shortcuts and closing without losing text. */
export function useCardWindow(fieldsRef: RefObject<HTMLDivElement | null>) {
  const { t } = useI18n();
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const { data: decks, loading: decksLoading, error: decksError } = useData(api.listDecks, []);
  const { data: folders } = useData(api.listFolders, []);
  const [view, setView] = useState<CardView>("edit");
  const [activeEditor, setActiveEditor] = useState<EditorView | null>(null);
  const [confirmingClose, setConfirmingClose] = useState(false);
  const [addedCount, setAddedCount] = useState(0);
  const form = useNoteForm(undefined, searchParams.get("deckId") ?? "", decks[0]?.id ?? "", {
    afterSave: () => {
      setView("edit");
      setAddedCount((count) => count + 1);
      focusFirstOpenField(fieldsRef.current);
    },
  });
  const deckAvailable = decks.some((deck) => deck.id === form.deckId);
  const title = t("Karte hinzufügen");

  function add() {
    if (deckAvailable && !form.busy && !confirmingClose) void form.save();
  }

  async function closeNow() {
    if (isTauri()) await getCurrentWindow().destroy();
    else navigate("/");
  }

  function requestClose() {
    if (form.hasContent) setConfirmingClose(true);
    else void closeNow();
  }

  const addLatest = useEffectEvent(add);

  const onShortcut = useEffectEvent((event: KeyboardEvent) => {
    if (event.key !== "Enter" || !(event.metaKey || event.ctrlKey)) return;
    // Otherwise the editor would insert a line break for this key.
    event.preventDefault();
    event.stopPropagation();
    if (event.repeat) return;
    // Leaving an input commits what it holds, such as a tag still being typed.
    if (document.activeElement instanceof HTMLInputElement) document.activeElement.blur();
    window.setTimeout(addLatest);
  });

  const onEscape = useEffectEvent((event: KeyboardEvent) => {
    if (event.key !== "Escape" || event.defaultPrevented || event.isComposing) return;
    // Open menus and dialogs claim Escape earlier, on the document.
    requestClose();
  });

  const onNativeClose = useEffectEvent((event: { preventDefault: () => void }) => {
    if (!form.hasContent) return;
    event.preventDefault();
    setConfirmingClose(true);
  });

  useEffect(() => {
    const shortcut = (event: KeyboardEvent) => onShortcut(event);
    const escape = (event: KeyboardEvent) => onEscape(event);
    window.addEventListener("keydown", shortcut, true);
    window.addEventListener("keydown", escape);
    return () => {
      window.removeEventListener("keydown", shortcut, true);
      window.removeEventListener("keydown", escape);
    };
  }, []);

  useEffect(() => {
    if (!isTauri()) return;
    const stopListening = getCurrentWindow().onCloseRequested((event) => onNativeClose(event));
    return () => void stopListening.then((stop) => stop());
  }, []);

  const onDeckRequested = useEffectEvent((deckId: string) => form.update({ deckId }));

  useEffect(() => {
    if (!isTauri()) return;
    const stopListening = getCurrentWindow().listen<string>(CARD_WINDOW_DECK_EVENT, (event) =>
      onDeckRequested(event.payload),
    );
    return () => void stopListening.then((stop) => stop());
  }, []);

  useEffect(() => {
    focusFirstOpenField(fieldsRef.current);
  }, [fieldsRef]);

  useEffect(() => {
    if (isTauri()) void getCurrentWindow().setTitle(title);
  }, [title]);

  useEffect(() => {
    if (!addedCount) return;
    const timer = window.setTimeout(() => setAddedCount(0), FEEDBACK_MS);
    return () => window.clearTimeout(timer);
  }, [addedCount]);

  return {
    form,
    decks,
    folders,
    decksLoading,
    deckAvailable,
    error: form.error || decksError,
    view,
    setView,
    activeEditor,
    setActiveEditor,
    addedCount,
    add,
    requestClose,
    closeNow,
    confirmingClose,
    setConfirmingClose,
  };
}
