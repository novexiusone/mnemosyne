import { useState } from "react";
import { Link, useParams } from "react-router-dom";
import { ArrowLeft, Pencil, Play, Plus, Trash2 } from "lucide-react";
import { api, notifyDataChanged } from "@/lib/tauri";
import type { Deck, NoteView } from "@/lib/types";
import { useData } from "@/hooks/use-data";
import { useI18n } from "@/features/settings/i18n";
import { openCardWindow } from "@/features/cards/open-card-window";
import { DeckDialog } from "@/features/decks/deck-dialog";
import { stripMarkdown, formatDate } from "@/lib/utils";
import { Button } from "@/components/arc/button/button";
import { SearchField } from "@/components/arc/search-field/search-field";
import { SortableDataTable } from "@/components/arc/sortable-data-table/sortable-data-table";
import { Badge } from "@/components/arc/badge/badge";
import { EmptyState } from "@/components/arc/empty-state/empty-state";
import { Alert } from "@/components/arc/alert/alert";
import { ButtonLink } from "@/components/button-link";
import { ConfirmDialog } from "@/components/confirm-dialog";

/** A mapped copy of NoteView, so rows satisfy the table's Record constraint. */
type NoteRow = { [Key in keyof NoteView]: NoteView[Key] } & { card: string; due: number };

export function DeckDetailPage() {
  const { deckId = "" } = useParams();
  const [query, setQuery] = useState("");
  const { t } = useI18n();
  const { data, loading, error } = useData(
    async () => ({ decks: await api.listDecks(), notes: await api.listNotes(deckId, query) }),
    { decks: [], notes: [] } as { decks: Deck[]; notes: NoteView[] },
    [deckId, query],
  );
  const deck = data.decks.find((item) => item.id === deckId);
  const rows: NoteRow[] = data.notes.map((note) => ({
    ...note,
    card: stripMarkdown(note.front),
    due: note.due_count ? 0 : note.updated_at,
  }));
  const studyable = deck ? deck.new_count + deck.learning_count + deck.due_count > 0 : false;
  return (
    <div className="flex max-w-[880px] flex-col gap-6">
      <Link
        to="/decks"
        className="inline-flex w-fit items-center gap-1.5 text-[13px] text-muted transition-colors hover:text-foreground"
      >
        <ArrowLeft size={16} strokeWidth={1.75} aria-hidden="true" />
        {t("Alle Decks")}
      </Link>
      <header className="flex items-end justify-between gap-5">
        <div className="min-w-0">
          <h1 className="truncate text-2xl font-semibold">{deck?.name ?? t("Deck")}</h1>
          <p className="mt-1 text-[13px] text-muted">
            {deck?.total_count ?? 0} {t("Lernkarten")} · {deck?.new_cards_per_day ?? 20}{" "}
            {t("neu pro Tag")}
            {deck?.description ? ` · ${deck.description}` : ""}
          </p>
        </div>
        <div className="flex shrink-0 gap-2">
          {deck && (
            <DeckDialog
              deck={deck}
              trigger={
                <Button variant="secondary">
                  <Pencil size={16} strokeWidth={1.75} aria-hidden="true" />
                  {t("Bearbeiten")}
                </Button>
              }
            />
          )}
          <ButtonLink to={`/review/${deckId}`} variant="primary" disabled={!studyable}>
            <Play size={16} strokeWidth={1.75} aria-hidden="true" />
            {t("Lernen")}
          </ButtonLink>
        </div>
      </header>
      <div className="flex items-end gap-2">
        <div className="flex-1">
          <SearchField
            clearLabel={t("Suche leeren")}
            label={t("Karten durchsuchen")}
            value={query}
            onValueChange={setQuery}
            placeholder={t("Karten und Tags durchsuchen …")}
          />
        </div>
        <Button variant="secondary" onClick={() => void openCardWindow(deckId)}>
          <Plus size={16} strokeWidth={1.75} aria-hidden="true" />
          {t("Karte")}
        </Button>
      </div>
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
      {!loading && !rows.length ? (
        <div className="rounded-panel border bg-background">
          <EmptyState
            title={t(query ? "Keine Treffer" : "Noch keine Karten")}
            description={t(
              query
                ? "Versuche einen anderen Suchbegriff."
                : "Füge die erste Karte zu diesem Deck hinzu.",
            )}
            action={
              query ? undefined : (
                <Button variant="secondary" onClick={() => void openCardWindow(deckId)}>
                  {t("Karte erstellen")}
                </Button>
              )
            }
          />
        </div>
      ) : (
        <SortableDataTable
          rows={rows}
          rowKey="id"
          sortLabels={{
            sort: t("Nach {column} sortieren"),
            sortCurrent: t("Nach {column} sortieren, aktuell {direction}"),
            sorted: t("Nach {column} sortiert, {direction}"),
            ascending: t("aufsteigend"),
            descending: t("absteigend"),
          }}
          caption={t("Karten in {name}", { name: deck?.name ?? t("Deck") })}
          itemName={{ one: t("Karte"), other: t("Karten") }}
          defaultSort={{ key: "due", direction: "asc" }}
          columns={[
            {
              key: "card",
              label: t("Karte"),
              render: (_value, note) => (
                <span className="block max-w-[420px]">
                  <span className="block truncate font-medium">{note.card}</span>
                  <span className="block truncate text-xs text-muted">
                    {note.tags || `${note.card_count} ${t("Lernkarten")}`}
                  </span>
                </span>
              ),
            },
            {
              key: "kind",
              label: t("Typ"),
              width: 120,
              render: (_value, note) => (
                <Badge tone={note.kind === "cloze" ? "info" : "neutral"} size="sm">
                  {note.kind === "cloze" ? `Cloze · ${note.card_count}` : "Basic"}
                </Badge>
              ),
            },
            {
              key: "due",
              label: t("Fällig"),
              width: 120,
              render: (_value, note) => (
                <span className="text-xs text-muted">
                  {note.due_count ? t("heute") : formatDate(note.updated_at)}
                </span>
              ),
            },
            {
              key: "id",
              label: t("Aktionen"),
              sortable: false,
              width: 96,
              render: (_value, note) => <NoteActions note={note} />,
            },
          ]}
        />
      )}
    </div>
  );
}

function NoteActions({ note }: { note: NoteView }) {
  const { t } = useI18n();
  return (
    <span className="flex justify-end gap-0.5">
      <ButtonLink
        to={`/cards/${note.id}/edit`}
        variant="ghost"
        size="sm"
        aria-label={t("Karte bearbeiten")}
      >
        <Pencil size={16} strokeWidth={1.75} aria-hidden="true" />
      </ButtonLink>
      <ConfirmDialog
        title={t("Karte löschen?")}
        description={t(
          "Die Notiz und ihre Lernkarten werden entfernt. Der bisherige Lernverlauf bleibt erhalten.",
        )}
        onConfirm={async () => {
          await api.deleteNote(note.id);
          notifyDataChanged();
        }}
        trigger={
          <Button variant="ghost" size="sm" aria-label={t("Karte löschen")}>
            <Trash2 size={16} strokeWidth={1.75} aria-hidden="true" />
          </Button>
        }
      />
    </span>
  );
}
