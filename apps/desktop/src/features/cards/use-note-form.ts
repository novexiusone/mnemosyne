import { useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import { api, errorMessage, notifyDataChanged } from "@/lib/tauri";
import type { CardKind, Occlusion } from "@/lib/types";
import { cardIndices } from "./card-kinds";

export interface NoteFields {
  deckId: string;
  kind: CardKind;
  front: string;
  back: string;
  hint: string;
  tags: string;
  caseSensitive: boolean;
  ignoreWhitespace: boolean;
  occlusions: Occlusion[];
}

/** Loads a note for editing, or starts an empty one, and saves it. */
export function useNoteForm(
  noteId: string | undefined,
  initialDeckId: string,
  fallbackDeck: string,
  options: {
    /** Keeps the form open: instead of leaving for the deck, it clears the content and calls this. */
    afterSave?: () => void;
  } = {},
) {
  const navigate = useNavigate();
  const [fields, setFields] = useState<NoteFields>({
    deckId: initialDeckId,
    kind: "basic",
    front: "",
    back: "",
    hint: "",
    tags: "",
    caseSensitive: true,
    ignoreWhitespace: true,
    occlusions: [],
  });
  const [loaded, setLoaded] = useState(!noteId);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const deckId = fields.deckId || fallbackDeck;
  const indices = cardIndices(fields.kind, fields.front, fields.occlusions.length);
  const hasContent = Boolean(
    fields.front.trim() ||
    fields.back.trim() ||
    fields.hint.trim() ||
    fields.tags.trim() ||
    fields.occlusions.length,
  );

  useEffect(() => {
    if (!noteId) return;
    void api
      .listNotes()
      .then((notes) => {
        const note = notes.find((item) => item.id === noteId);
        if (!note) {
          setError("Karte wurde nicht gefunden.");
          return;
        }
        setFields({
          deckId: note.deck_id,
          kind: note.kind,
          front: note.front,
          back: note.back,
          hint: note.hint ?? "",
          tags: note.tags,
          caseSensitive: note.case_sensitive ?? true,
          ignoreWhitespace: note.ignore_whitespace ?? true,
          occlusions: note.occlusions ?? [],
        });
        setLoaded(true);
      })
      .catch((reason) => setError(errorMessage(reason)));
  }, [noteId]);

  function validationError() {
    if (!fields.front.trim() && fields.kind !== "image_occlusion")
      return "Die Karte braucht noch Inhalt.";
    if (fields.kind === "cloze" && !indices.length)
      return "Markiere ein Wort und klicke auf „Lücke“.";
    if (fields.kind === "typein" && !fields.back.trim()) return "Gib die richtige Antwort ein.";
    if (fields.kind === "image_occlusion" && !fields.front.trim())
      return "Wähle zuerst ein Bild aus.";
    if (fields.kind === "image_occlusion" && !fields.occlusions.length)
      return "Füge mindestens eine Maske hinzu.";
    return "";
  }

  async function save() {
    const problem = validationError();
    setError(problem);
    if (problem) return;
    setBusy(true);
    const input = {
      deck_id: deckId,
      kind: fields.kind,
      front: fields.front,
      back: fields.back,
      hint: fields.hint,
      tags: fields.tags,
      case_sensitive: fields.caseSensitive,
      ignore_whitespace: fields.ignoreWhitespace,
      occlusions: fields.occlusions,
    };
    try {
      if (noteId) await api.updateNote(noteId, input);
      else await api.createNote(input);
      notifyDataChanged();
      if (options.afterSave) {
        setFields((current) => ({
          ...current,
          front: "",
          back: "",
          hint: "",
          tags: "",
          occlusions: [],
        }));
        options.afterSave();
      } else {
        navigate(`/decks/${deckId}`);
      }
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  return {
    fields,
    deckId,
    indices,
    hasContent,
    loaded,
    busy,
    error,
    setError,
    save,
    update: (patch: Partial<NoteFields>) => setFields((current) => ({ ...current, ...patch })),
  };
}
