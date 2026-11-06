import { useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import type { EditorView } from "@codemirror/view";
import { api } from "@/lib/tauri";
import { useData } from "@/hooks/use-data";
import { useI18n } from "@/features/settings/i18n";
import { CardSurface } from "@/features/cards/card-surface";
import { deckOptions } from "@/features/cards/deck-options";
import { HintField } from "@/features/cards/hint-field";
import { KindPicker } from "@/features/cards/kind-picker";
import { useNoteForm } from "@/features/cards/use-note-form";
import type { CardView } from "@/features/cards/view-toggle";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import { Select } from "@/components/arc/select/select";
import { Skeleton } from "@/components/arc/skeleton/skeleton";
import { TagInput } from "@/components/arc/tag-input/tag-input";

export function CardEditorPage() {
  const { noteId } = useParams();
  const navigate = useNavigate();
  const { t } = useI18n();
  const { data: decks, loading } = useData(api.listDecks, []);
  const { data: folders } = useData(api.listFolders, []);
  const form = useNoteForm(noteId, "", decks[0]?.id ?? "");
  const { fields, update, indices } = form;
  const [view, setView] = useState<CardView>("edit");
  const [activeEditor, setActiveEditor] = useState<EditorView | null>(null);
  const editing = view === "edit";

  return (
    <div className="mx-auto flex w-full max-w-[720px] flex-col gap-4">
      <header className="flex flex-wrap items-end gap-3">
        <h1 className="flex-[1_1_200px] text-2xl font-semibold">{t("Karte bearbeiten")}</h1>
        <div className="min-w-[200px]">
          <Select
            label={t("Deck")}
            value={form.deckId}
            onValueChange={(deckId) => update({ deckId })}
            disabled={loading}
            placeholder={t("Deck auswählen")}
            options={deckOptions(decks, folders, t("Leer"))}
          />
        </div>
      </header>
      {!form.loaded && !form.error ? (
        <Skeleton label={t("Karte wird geladen …")} lines={6} />
      ) : (
        <>
          <KindPicker
            value={fields.kind}
            onChange={(kind) => {
              setActiveEditor(null);
              update({ kind });
            }}
          />
          <CardSurface
            key={fields.kind}
            fields={fields}
            update={update}
            indices={indices}
            view={view}
            onViewChange={setView}
            activeEditor={activeEditor}
            onFocusEditor={setActiveEditor}
            onError={form.setError}
          />
          {editing && (
            <>
              <HintField value={fields.hint} onChange={(hint) => update({ hint })} />
              <TagInput
                labels={{
                  added: t("{tag} hinzugefügt"),
                  removed: t("{tag} entfernt"),
                  remove: t("{tag} entfernen"),
                }}
                label={t("Tags")}
                value={fields.tags.split(/\s+/).filter(Boolean)}
                onValueChange={(next) => update({ tags: next.join(" ") })}
                placeholder={t("Tag hinzufügen")}
              />
            </>
          )}
          {form.error && (
            <Alert tone="danger" title={t("Fehler")}>
              {t(form.error)}
            </Alert>
          )}
          <footer className="flex flex-wrap items-center gap-2.5 pt-1">
            <span className="mr-auto text-[13px] text-muted">
              {indices.length === 1
                ? t("Ergibt 1 Karte")
                : t("Ergibt {count} Karten", { count: indices.length })}
            </span>
            <Button type="button" variant="ghost" onClick={() => navigate(-1)}>
              {t("Abbrechen")}
            </Button>
            <Button
              type="button"
              loading={form.busy}
              disabled={!form.deckId}
              onClick={() => void form.save()}
            >
              {t("Karte speichern")}
            </Button>
          </footer>
        </>
      )}
    </div>
  );
}
