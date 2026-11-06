import { useMemo } from "react";
import { SearchX } from "lucide-react";
import type { Deck, DeckFolder } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { buildLibrary } from "@/features/decks/library-model";
import { useLibraryActions } from "@/features/decks/use-library-actions";
import { useCollapsedFolders } from "@/features/decks/use-collapsed-folders";
import { LibraryTable } from "@/features/decks/library-table";
import { Alert } from "@/components/arc/alert/alert";

export function DeckLibrary({
  decks,
  folders,
  query,
}: {
  decks: Deck[];
  folders: DeckFolder[];
  query: string;
}) {
  const { t } = useI18n();
  const searching = query.trim().length > 0;
  const library = useMemo(() => buildLibrary(decks, folders, query), [decks, folders, query]);
  const actions = useLibraryActions(decks, folders);
  const { isOpen, setOpen } = useCollapsedFolders();
  const empty = !library.nodes.length && !library.loose.length;

  return (
    <div className="flex flex-col gap-3">
      {actions.error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(actions.error)}
        </Alert>
      )}
      {empty ? (
        <p className="flex flex-col items-center gap-2 rounded-panel bg-background px-3 py-10 text-center text-[13px] text-muted">
          <SearchX size={20} strokeWidth={1.75} aria-hidden="true" />
          {t("Keine Decks oder Ordner für „{query}“.", { query: query.trim() })}
        </p>
      ) : (
        <LibraryTable
          library={library}
          folders={folders}
          actions={actions}
          reorderable={!searching && !actions.busy}
          isOpen={searching ? () => true : isOpen}
          setOpen={setOpen}
        />
      )}
    </div>
  );
}
