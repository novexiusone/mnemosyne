import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import { ActivityHeatmap } from "@/components/arc/activity-heatmap/activity-heatmap";
import { useI18n } from "@/features/settings/i18n";
import type { ActivityDay } from "@/lib/types";
import { localDate } from "@/lib/utils";

// Mirrors the cell sizing of the Arc heatmap stylesheet, so the shown range fills the width without scrolling.
const LABEL = 30;
const GAP = 3;
const MIN_WEEKS = 13;
const MAX_WEEKS = 53;

function weeksThatFit(width: number) {
  const cell = Math.min(15, Math.max(9, (width - LABEL - GAP * MAX_WEEKS) / MAX_WEEKS));
  const weeks = Math.floor((width - LABEL) / (cell + GAP));
  return Math.min(MAX_WEEKS, Math.max(MIN_WEEKS, weeks));
}

export function Heatmap({ activity }: { activity: ActivityDay[] }) {
  const { t, language } = useI18n();
  const container = useRef<HTMLDivElement>(null);
  const [weeks, setWeeks] = useState(26);
  useEffect(() => {
    const node = container.current;
    if (!node) return;
    const observer = new ResizeObserver(([entry]) =>
      setWeeks(weeksThatFit(entry.contentRect.width)),
    );
    observer.observe(node);
    return () => observer.disconnect();
  }, []);

  // Arc rebuilds every cell when this object changes, so it stays the same between renders.
  const labels = useMemo(
    () => ({
      none: t("Keine {unit}"),
      noneInline: t("keine {unit}"),
      range: t("{from} bis {to} {unit}"),
      rangeOpen: t("{from} oder mehr {unit}"),
      day: t("Tag"),
      days: t("Tage"),
      daysWith: t("{days} mit {range}"),
      hint: t("Dunklere Felder bedeuten mehr {unit}. Stufen: {ranges}."),
      highlight: t("Tage nach Stufe hervorheben"),
      highlightLevel: t("Tage mit {range} hervorheben"),
    }),
    [t],
  );

  const daysThisWeek = ((new Date().getDay() + 6) % 7) + 1;
  const days = (weeks - 1) * 7 + daysThisWeek;
  const values = useMemo(() => {
    const counts = new Map(activity.map((day) => [day.date, day.count]));
    const result: ActivityDay[] = [];
    const cursor = new Date();
    cursor.setHours(12, 0, 0, 0);
    cursor.setDate(cursor.getDate() - days + 1);
    for (let index = 0; index < days; index++) {
      const date = localDate(cursor);
      result.push({ date, count: counts.get(date) ?? 0 });
      cursor.setDate(cursor.getDate() + 1);
    }
    return result;
  }, [activity, days]);

  return (
    <div
      ref={container}
      className="min-w-0"
      style={{ "--heatmap-surface": "var(--background)" } as CSSProperties}
    >
      <ActivityHeatmap
        days={values}
        label={t("Aktivität")}
        period={t("den letzten {count} Wochen", { count: weeks })}
        unit={{ one: t("Wiederholung"), other: t("Wiederholungen") }}
        thresholds={[4, 14, 29]}
        weekStartsOn={1}
        legendLabels={{ less: t("Weniger"), more: t("Mehr") }}
        labels={labels}
        locale={language === "de" ? "de-DE" : "en-US"}
      />
    </div>
  );
}
