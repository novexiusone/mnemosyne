import { useState } from "react";
import { useSearchParams } from "react-router-dom";
import { FolderPlus, Layers3, Plus } from "lucide-react";
import { api } from "@/lib/tauri";
import { useData } from "@/hooks/use-data";
import { useI18n } from "@/features/settings/i18n";
import { DeckDialog } from "@/features/decks/deck-dialog";
import { DeckLibrary } from "@/features/decks/deck-library";
import { FolderDialog } from "@/features/decks/folder-dialog";
import { Button } from "@/components/arc/button/button";
import { SearchField } from "@/components/arc/search-field/search-field";
import { EmptyState } from "@/components/arc/empty-state/empty-state";
import { Alert } from "@/components/arc/alert/alert";
import { Skeleton } from "@/components/arc/skeleton/skeleton";

export function DecksPage() {
  const { data: decks, loading, error } = useData(api.listDecks, []);
  const { data: folders } = useData(api.listFolders, []);
  const [creatingFolder, setCreatingFolder] = useState(false);
  const [params, setParams] = useSearchParams();
  const query = params.get("q") ?? "";
  const setQuery = (value: string) => setParams(value ? { q: value } : {}, { replace: true });
  const { t } = useI18n();
  return (
    <div className="flex max-w-[960px] flex-col gap-4">
      <header className="flex flex-wrap items-center gap-3">
        <h1 className="mr-auto text-2xl font-semibold">{t("Decks")}</h1>
        <div className="w-56 [&_label]:sr-only">
          <SearchField
            clearLabel={t("Suche leeren")}
            label={t("Decks durchsuchen")}
            value={query}
            onValueChange={setQuery}
            placeholder={t("Suchen")}
          />
        </div>
        <Button variant="secondary" onClick={() => setCreatingFolder(true)}>
          <FolderPlus size={16} strokeWidth={1.75} aria-hidden="true" />
          {t("Neuer Ordner")}
        </Button>
        <DeckDialog
          trigger={
            <Button>
              <Plus size={16} strokeWidth={1.75} aria-hidden="true" />
              {t("Neues Deck")}
            </Button>
          }
        />
      </header>
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
      {loading && !decks.length ? (
        <Skeleton label={t("Decks werden geladen …")} lines={5} />
      ) : decks.length || folders.length ? (
        <DeckLibrary decks={decks} folders={folders} query={query} />
      ) : (
        <div className="rounded-panel bg-background">
          <EmptyState
            icon={<Layers3 size={24} strokeWidth={1.75} />}
            title={t("Noch keine Decks")}
            description={t("Erstelle ein Deck oder importiere eine Anki-Sammlung.")}
            action={
              <DeckDialog
                trigger={<Button variant="secondary">{t("Erstes Deck anlegen")}</Button>}
              />
            }
          />
        </div>
      )}
      {creatingFolder && <FolderDialog onClose={() => setCreatingFolder(false)} />}
    </div>
  );
}
