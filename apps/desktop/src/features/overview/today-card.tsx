import { Progress } from "@/components/arc/progress/progress";
import { ButtonLink } from "@/components/button-link";
import { useI18n } from "@/features/settings/i18n";
import { StatTile } from "@/features/overview/stat-tile";
import { Surface } from "@/features/overview/surface";
import type { Deck } from "@/lib/types";

const SECONDS_PER_CARD = 20;

export function TodayCard({ decks, done }: { decks: Deck[]; done: number }) {
  const { t } = useI18n();
  const counts = decks.reduce(
    (sum, deck) => ({
      new: sum.new + deck.new_count,
      learning: sum.learning + deck.learning_count,
      due: sum.due + deck.due_count,
    }),
    { new: 0, learning: 0, due: 0 },
  );
  const open = counts.new + counts.learning + counts.due;
  const minutes = Math.ceil((open * SECONDS_PER_CARD) / 60);
  const goal = done + open;
  return (
    <Surface aria-labelledby="today-heading" className="flex-[1_1_420px] gap-4 p-6">
      <div className="flex flex-col gap-0.5">
        <h2 id="today-heading" className="text-sm font-medium text-muted">
          {t("Heute fällig")}
        </h2>
        <p className="flex items-baseline gap-2.5">
          <span className="text-3xl leading-[1.1] font-semibold tracking-[-0.02em] tabular-nums">
            {open}
          </span>
          <span className="text-sm text-muted">
            {open ? t("Karten · ca. {minutes} Min.", { minutes }) : t("Karten")}
          </span>
        </p>
      </div>
      <dl aria-label={t("Kartentypen")} className="grid grid-cols-3 gap-2">
        <StatTile
          label={t("Neu")}
          value={counts.new}
          tone={counts.new ? "text-info" : "text-muted"}
        />
        <StatTile
          label={t("Lernen")}
          value={counts.learning}
          tone={counts.learning ? "text-danger" : "text-muted"}
        />
        <StatTile
          label={t("Fällig")}
          value={counts.due}
          tone={counts.due ? "text-success" : "text-muted"}
        />
      </dl>
      <div className="flex flex-col gap-2">
        <div className="flex justify-between text-[13px]">
          <span className="text-muted">{t("Heute erledigt")}</span>
          <span className="tabular-nums">{t("{done} von {goal}", { done, goal })}</span>
        </div>
        <Progress aria-label={t("Tagesfortschritt")} value={done} max={Math.max(goal, 1)} />
      </div>
      <ButtonLink to="/review" variant="primary" disabled={!open}>
        {t(open ? "Lernen starten" : "Alles erledigt")}
        {open > 0 && (
          <span className="rounded-full bg-accent-foreground/20 px-2 text-xs tabular-nums">
            {open}
          </span>
        )}
      </ButtonLink>
    </Surface>
  );
}
