import { X } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { Progress } from "@/components/arc/progress/progress";
import { ButtonLink } from "@/components/button-link";
import type { CardView } from "@/lib/types";

const isLearning = (card: CardView) => card.state === 1 || card.state === 3;

export function SessionHeader({
  title,
  exitTo,
  queue,
  done,
  total,
}: {
  title: string;
  exitTo: string;
  queue: CardView[];
  done: number;
  total: number;
}) {
  const { t } = useI18n();
  return (
    <header className="flex flex-wrap items-center gap-x-6 gap-y-4 px-6 py-4">
      <div className="flex min-w-0 flex-[1_1_200px] items-center gap-2.5">
        <ButtonLink to={exitTo} variant="ghost" size="sm" aria-label={t("Sitzung beenden")}>
          <X size={20} strokeWidth={1.5} aria-hidden="true" />
        </ButtonLink>
        <span className="truncate font-medium">{title}</span>
      </div>
      <div className="flex max-w-[480px] flex-[2_1_320px] items-center gap-3">
        <Progress
          className="flex-1"
          aria-label={t("Fortschritt der Sitzung")}
          value={done}
          max={Math.max(total, 1)}
        />
        <span className="min-w-10 text-right text-[13px] tabular-nums text-muted">
          {done} / {total}
        </span>
      </div>
      <dl className="flex flex-[1_1_200px] items-center justify-end gap-4 text-[13px]">
        <Count
          label={t("Neu")}
          value={queue.filter((card) => card.state === 0).length}
          tone="text-info"
        />
        <Count label={t("Lernen")} value={queue.filter(isLearning).length} tone="text-danger" />
        <Count
          label={t("Fällig")}
          value={queue.filter((card) => card.state === 2).length}
          tone="text-success"
        />
      </dl>
    </header>
  );
}

function Count({ label, value, tone }: { label: string; value: number; tone: string }) {
  return (
    <div className="flex items-baseline gap-1">
      <dd className={`font-semibold tabular-nums ${tone}`}>{value}</dd>
      <dt className="text-muted">{label}</dt>
    </div>
  );
}
