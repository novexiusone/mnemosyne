import { useState } from "react";
import { useNavigate } from "react-router-dom";
import { api, errorMessage, notifyDataChanged } from "@/lib/tauri";
import type { AiCardKind, AiDraft, NoteInput } from "@/lib/types";
import { extractText } from "./extract-text";

export type Draft = AiDraft & { id: string; selected: boolean; rewriting: boolean };
export type Amount = "auto" | "10" | "25" | "50";
export interface SourceOptions {
  newDeck: boolean;
  deckName: string;
  deckId: string;
  kinds: AiCardKind[];
  amount: Amount;
  focus: string;
  withHints: boolean;
}

const MORE_CARDS = 10;

function toDrafts(cards: AiDraft[]): Draft[] {
  return cards.map((card) => ({
    ...card,
    id: crypto.randomUUID(),
    selected: true,
    rewriting: false,
  }));
}

/** Everything behind the AI deck flow: the material, the drafts and saving them. */
export function useDeckGenerator() {
  const navigate = useNavigate();
  const [files, setFiles] = useState<{ name: string; text: string }[]>([]);
  const [pasted, setPasted] = useState("");
  const [options, setOptions] = useState<SourceOptions>({
    newDeck: true,
    deckName: "",
    deckId: "",
    kinds: ["basic", "cloze"],
    amount: "auto",
    focus: "",
    withHints: true,
  });
  const [drafts, setDrafts] = useState<Draft[]>([]);
  const [reviewing, setReviewing] = useState(false);
  const [busy, setBusy] = useState(false);
  const [readingFiles, setReadingFiles] = useState(false);
  const [error, setError] = useState("");
  const material = [...files.map((file) => `# ${file.name}\n\n${file.text}`), pasted]
    .filter((part) => part.trim())
    .join("\n\n");

  async function attempt(action: () => Promise<void>) {
    setBusy(true);
    setError("");
    try {
      await action();
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  async function readFiles(next: File[]) {
    setReadingFiles(true);
    setError("");
    try {
      setFiles(
        await Promise.all(
          next.map(async (file) => ({ name: file.name, text: await extractText(file) })),
        ),
      );
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setReadingFiles(false);
    }
  }

  function request(count: number | null, avoid: string[]) {
    return api.generateCards({
      text: material,
      kinds: options.kinds,
      count,
      focus: options.focus,
      with_hints: options.withHints,
      avoid,
    });
  }

  const generate = () =>
    attempt(async () => {
      const count = options.amount === "auto" ? null : Number(options.amount);
      const generation = await request(count, []);
      setDrafts(toDrafts(generation.cards));
      setOptions((current) => ({
        ...current,
        deckName: current.deckName.trim() || generation.deck_name,
      }));
      setReviewing(true);
    });

  const generateMore = () =>
    attempt(async () => {
      const generation = await request(
        MORE_CARDS,
        drafts.map((draft) => draft.front),
      );
      setDrafts((current) => [...current, ...toDrafts(generation.cards)]);
    });

  function updateDraft(id: string, patch: Partial<Draft>) {
    setDrafts((current) =>
      current.map((draft) => (draft.id === id ? { ...draft, ...patch } : draft)),
    );
  }

  async function rewrite(draft: Draft) {
    updateDraft(draft.id, { rewriting: true });
    setError("");
    try {
      const { kind, front, back, hint, tags } = draft;
      const next = await api.rewriteCard(material, { kind, front, back, hint, tags });
      updateDraft(draft.id, { ...next, rewriting: false });
    } catch (reason) {
      updateDraft(draft.id, { rewriting: false });
      setError(errorMessage(reason));
    }
  }

  const save = () =>
    attempt(async () => {
      const notes: NoteInput[] = drafts
        .filter((draft) => draft.selected)
        .map(({ kind, front, back, hint, tags }) => ({
          deck_id: options.deckId,
          kind,
          front,
          back,
          hint,
          tags,
        }));
      let deckId = options.deckId;
      if (options.newDeck) {
        deckId = (await api.createDeckWithNotes({ name: options.deckName }, notes)).id;
      } else {
        await api.createNotes(notes);
      }
      notifyDataChanged();
      navigate(`/decks/${deckId}`);
    });

  return {
    files,
    pasted,
    setPasted,
    options,
    setOptions,
    material,
    drafts,
    reviewing,
    setReviewing,
    busy,
    readingFiles,
    error,
    setError,
    readFiles,
    generate,
    generateMore,
    updateDraft,
    removeDraft: (id: string) => setDrafts((current) => current.filter((draft) => draft.id !== id)),
    rewrite,
    save,
  };
}
