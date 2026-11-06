import { Check, RotateCcw } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { Button } from "@/components/arc/button/button";
import { ButtonLink } from "@/components/button-link";
import { ratings } from "@/features/review/ratings";

export function SessionSummary({
  results,
  exitTo,
  exitLabel,
  onRestart,
}: {
  results: Map<number, number>;
  exitTo: string;
  exitLabel: string;
  onRestart: () => void;
}) {
  const { t } = useI18n();
  const reviewed = [...results.values()].reduce((sum, count) => sum + count, 0);
  return (
    <section className="flex w-full max-w-[560px] flex-col items-center gap-6 rounded-panel border bg-surface p-12 text-center shadow-[var(--shadow-raised)]">
      <span className="flex size-14 items-center justify-center rounded-control bg-success/10 text-success">
        <Check size={28} strokeWidth={1.8} aria-hidden="true" />
      </span>
      <div className="flex flex-col gap-1">
        <h1 className="text-2xl font-semibold">
          {t(reviewed ? "Deck für heute geschafft" : "Alles erledigt")}
        </h1>
        <span className="text-muted">
          {t(
            reviewed
              ? "Deine nächsten Karten erscheinen, sobald sie fällig sind."
              : "In dieser Auswahl sind aktuell keine Karten fällig. Das Tageslimit für neue Karten könnte bereits erreicht sein.",
          )}
        </span>
      </div>
      {reviewed > 0 && (
        <dl className="grid w-full grid-cols-4 gap-2">
          {ratings.map((item) => (
            <div
              key={item.rating}
              className="flex flex-col-reverse items-center rounded-control bg-surface-muted px-2 py-3"
            >
              <dt className="text-xs text-muted">{t(item.label)}</dt>
              <dd className="text-xl font-semibold tabular-nums">
                {results.get(item.rating) ?? 0}
              </dd>
            </div>
          ))}
        </dl>
      )}
      <div className="flex flex-wrap justify-center gap-2">
        <Button variant="secondary" onClick={onRestart}>
          <RotateCcw size={16} strokeWidth={1.75} aria-hidden="true" />
          {t("Queue prüfen")}
        </Button>
        <ButtonLink to={exitTo} variant="primary">
          {exitLabel}
        </ButtonLink>
      </div>
    </section>
  );
}
