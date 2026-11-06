import { Minus, TrendingDown, TrendingUp } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { Surface } from "@/features/overview/surface";
import { ScoreRing } from "@/features/overview/score-ring";
import { StatTile } from "@/features/overview/stat-tile";
import { levelFor, type MemoryScore } from "@/features/overview/score";
import { cn } from "@/lib/utils";

const percent = (value: number) => `${Math.round(value * 100)} %`;

export function ScoreCard({ score }: { score: MemoryScore | null }) {
  const { t } = useI18n();
  const level = score && levelFor(score.value);
  return (
    <Surface aria-labelledby="score-heading" className="flex-[1_1_420px] gap-4 p-6">
      <div className="flex items-center justify-between gap-3">
        <h2 id="score-heading" className="text-sm font-medium text-muted">
          {t("Dein Score")}
        </h2>
        {score && score.weeklyChange !== null && <ChangeBadge change={score.weeklyChange} />}
      </div>
      <div className="flex items-center gap-5">
        <ScoreRing value={score?.value ?? null} />
        <div className="flex min-w-0 flex-col gap-1.5">
          <p className="text-lg leading-tight font-semibold">
            {t(level?.title ?? "Noch kein Score")}
          </p>
          <p className="text-[13px] leading-normal text-muted">
            {t(level?.message ?? "Lerne deine ersten Karten, dann erscheint hier dein Score.")}
          </p>
        </div>
      </div>
      {score && (
        <dl className="mt-auto grid grid-cols-3 gap-2">
          <StatTile label={t("Gedächtnis")} value={percent(score.memory)} />
          <StatTile label={t("Pünktlich")} value={percent(score.punctuality)} />
          <StatTile
            label={t("Aktiv")}
            value={`${score.activeDays}`}
            suffix={`/${score.windowDays}`}
          />
        </dl>
      )}
    </Surface>
  );
}

function ChangeBadge({ change }: { change: number }) {
  const { t } = useI18n();
  const Icon = change > 0 ? TrendingUp : change < 0 ? TrendingDown : Minus;
  const text = change > 0 ? `+${change}` : change < 0 ? `−${Math.abs(change)}` : "± 0";
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-xs font-medium",
        change > 0 && "bg-success/12 text-success",
        change < 0 && "bg-danger/12 text-danger",
        change === 0 && "bg-surface-muted text-muted",
      )}
    >
      <Icon size={14} strokeWidth={1.75} aria-hidden="true" />
      {t("{change} diese Woche", { change: text })}
    </span>
  );
}
