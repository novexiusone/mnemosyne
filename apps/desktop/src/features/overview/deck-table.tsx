import { useState } from "react";
import { Link } from "react-router-dom";
import { BookOpen, PartyPopper } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { Surface } from "@/features/overview/surface";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { EmptyState } from "@/components/arc/empty-state/empty-state";
import { ButtonLink } from "@/components/button-link";
import type { Deck } from "@/lib/types";
import { formatDate } from "@/lib/utils";

type Sort = "due" | "name" | "recent";

const open = (deck: Deck) => deck.new_count + deck.learning_count + deck.due_count;

const sorters: Record<Sort, (a: Deck, b: Deck) => number> = {
  due: (a, b) => open(b) - open(a) || a.name.localeCompare(b.name),
  name: (a, b) => a.name.localeCompare(b.name),
  recent: (a, b) => b.updated_at - a.updated_at,
};

export function DeckTable({ decks }: { decks: Deck[] }) {
  const { t } = useI18n();
  const [sort, setSort] = useState<Sort>("due");
  const sorted = decks.filter((deck) => open(deck) > 0).sort(sorters[sort]);
  return (
    <Surface aria-labelledby="decks-heading" className="p-2">
      <div className="flex items-center justify-between px-5 pb-3 pt-4">
        <h2 id="decks-heading" className="text-lg font-semibold">
          {t("Decks")}
        </h2>
        <SegmentedControl
          className="quiet-switch"
          label={t("Sortierung")}
          value={sort}
          onValueChange={(value) => setSort(value as Sort)}
          options={[
            { value: "due", label: t("Fällig") },
            { value: "name", label: t("Name") },
            { value: "recent", label: t("Zuletzt") },
          ]}
        />
      </div>
      {sorted.length ? (
        <div className="overflow-x-auto">
          <table className="w-full min-w-[560px] border-separate border-spacing-0 text-[13px]">
            <thead>
              <tr className="text-xs text-muted">
                <th scope="col" className="px-5 py-2 text-left font-medium">
                  {t("Deck")}
                </th>
                <Heading>{t("Neu")}</Heading>
                <Heading>{t("Lernen")}</Heading>
                <Heading>{t("Fällig")}</Heading>
                <th scope="col" className="w-28 px-5 py-2">
                  <span className="sr-only">{t("Aktion")}</span>
                </th>
              </tr>
            </thead>
            <tbody>
              {sorted.map((deck) => (
                <tr
                  key={deck.id}
                  className="transition-colors duration-(--duration-fast) hover:bg-surface-hover"
                >
                  <td className="border-t border-border px-5 py-3">
                    <Link to={`/decks/${deck.id}`} className="flex flex-col">
                      <span className="font-medium">{deck.name}</span>
                      <span className="text-xs text-muted">
                        {t("{count} Karten · {date}", {
                          count: deck.total_count,
                          date: formatDate(deck.updated_at),
                        })}
                      </span>
                    </Link>
                  </td>
                  <Cell value={deck.new_count} tone="text-info" />
                  <Cell value={deck.learning_count} tone="text-danger" />
                  <Cell value={deck.due_count} tone="text-success" />
                  <td className="border-t border-border px-5 py-2 text-right">
                    <ButtonLink
                      to={`/review/${deck.id}`}
                      variant="ghost"
                      size="sm"
                      aria-label={t("{name} lernen", { name: deck.name })}
                    >
                      {t("Lernen")}
                    </ButtonLink>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : decks.length ? (
        <EmptyState
          icon={<PartyPopper size={24} strokeWidth={1.75} />}
          title={t("Alles gelernt")}
          description={t("Heute wartet in keinem Deck mehr etwas auf dich.")}
        />
      ) : (
        <EmptyState
          icon={<BookOpen size={24} strokeWidth={1.75} />}
          title={t("Noch keine Decks")}
          description={t("Lege dein erstes Deck an oder importiere deine bestehenden Anki-Karten.")}
          action={
            <ButtonLink to="/create" variant="secondary">
              {t("Deck erstellen")}
            </ButtonLink>
          }
        />
      )}
    </Surface>
  );
}

function Heading({ children }: { children: string }) {
  return (
    <th scope="col" className="w-[72px] px-3 py-2 text-right font-medium">
      {children}
    </th>
  );
}

function Cell({ value, tone }: { value: number; tone: string }) {
  return (
    <td
      className={`border-t border-border px-3 py-3 text-right tabular-nums ${value ? tone : "text-muted"}`}
    >
      {value}
    </td>
  );
}
