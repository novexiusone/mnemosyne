import { Button } from "@/components/arc/button/button";
import { useI18n } from "@/features/settings/i18n";
import { Rating, type Grade } from "@/lib/scheduler";
import { formatInterval } from "@/lib/utils";
import { ratings } from "@/features/review/ratings";

export function RatingBar({
  intervals,
  disabled,
  onRate,
}: {
  intervals: Map<number, number>;
  disabled: boolean;
  onRate: (rating: Grade) => void;
}) {
  const { t } = useI18n();
  return (
    <div
      role="group"
      aria-label={t("Wie gut wusstest du es?")}
      className="flex flex-wrap justify-center gap-1 rounded-control border bg-background p-1"
    >
      {ratings.map((item) => (
        <Button
          key={item.rating}
          variant={item.rating === Rating.Good ? "primary" : "ghost"}
          disabled={disabled}
          onClick={() => onRate(item.rating)}
          aria-label={`${t(item.label)}, ${t("Taste")} ${item.key}`}
          style={{ width: 136, minHeight: 64 }}
        >
          <span className="flex flex-col items-center gap-0.5">
            <span
              className={`text-sm font-semibold ${item.rating === Rating.Again ? "text-danger" : ""}`}
            >
              {t(item.label)}
            </span>
            <span className="text-xs tabular-nums opacity-80">
              {intervals.has(item.rating) ? formatInterval(intervals.get(item.rating)!) : "…"} ·{" "}
              {item.key}
            </span>
          </span>
        </Button>
      ))}
    </div>
  );
}
