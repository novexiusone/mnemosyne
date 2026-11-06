import { Flame } from "lucide-react";
import { api } from "@/lib/tauri";
import { useData } from "@/hooks/use-data";
import { useI18n } from "@/features/settings/i18n";
import { TodayCard } from "@/features/overview/today-card";
import { ScoreCard } from "@/features/overview/score-card";
import { loadScore, type MemoryScore } from "@/features/overview/score";
import { DeckTable } from "@/features/overview/deck-table";
import { Surface } from "@/features/overview/surface";
import { reviewsToday } from "@/features/overview/activity";
import { Alert } from "@/components/arc/alert/alert";
import { Skeleton } from "@/components/arc/skeleton/skeleton";
import { Heatmap } from "@/components/heatmap";
import type { Dashboard, Deck } from "@/lib/types";

function greeting(hour: number) {
  if (hour < 11) return "Guten Morgen";
  if (hour < 18) return "Guten Tag";
  return "Guten Abend";
}

export function OverviewPage() {
  const { data, loading, error } = useData(
    async () => ({
      dashboard: await api.dashboard(),
      decks: await api.listDecks(),
      score: await loadScore(),
    }),
    { dashboard: null, decks: [], score: null } as {
      dashboard: Dashboard | null;
      decks: Deck[];
      score: MemoryScore | null;
    },
  );
  const { t, language } = useI18n();
  if (error)
    return (
      <Alert tone="danger" title={t("Fehler")}>
        {t(error)}
      </Alert>
    );
  if (loading && !data.dashboard) return <Skeleton label={t("Übersicht wird geladen")} lines={6} />;
  if (!data.dashboard) return null;
  const { dashboard, decks, score } = data;
  const locale = language === "de" ? "de-DE" : "en-US";
  const now = new Date();
  return (
    <div className="flex flex-col gap-6">
      <header className="flex flex-wrap items-end justify-between gap-4">
        <div className="flex flex-col gap-1">
          <span className="text-[13px] text-muted">
            {new Intl.DateTimeFormat(locale, {
              weekday: "long",
              day: "numeric",
              month: "long",
            }).format(now)}
          </span>
          <h1 className="text-2xl font-semibold ">{t(greeting(now.getHours()))}</h1>
        </div>
        {dashboard.streak > 0 && (
          <span className="inline-flex items-center gap-1.5 rounded-full bg-surface-muted px-3 py-1 text-[13px] font-medium tabular-nums">
            <Flame size={15} strokeWidth={1.75} aria-hidden="true" />
            {t(dashboard.streak === 1 ? "{count} Tag Serie" : "{count} Tage Serie", {
              count: dashboard.streak,
            })}
          </span>
        )}
      </header>
      <div className="flex flex-wrap gap-6">
        <ScoreCard score={score} />
        <TodayCard decks={decks} done={reviewsToday(dashboard.activity)} />
      </div>
      <DeckTable decks={decks} />
      <Surface aria-labelledby="activity-heading" className="gap-4 p-7">
        <h2 id="activity-heading" className="text-lg font-semibold">
          {t("Aktivität")}
        </h2>
        <Heatmap activity={dashboard.activity} />
      </Surface>
    </div>
  );
}
