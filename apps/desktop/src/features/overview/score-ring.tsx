import { motion, useReducedMotion } from "motion/react";
import { useI18n } from "@/features/settings/i18n";

const SIZE = 112;
const STROKE = 9;
const RADIUS = (SIZE - STROKE) / 2;

/** The circular score gauge; fills up to `value` when it first appears. */
export function ScoreRing({ value }: { value: number | null }) {
  const { t } = useI18n();
  const reduced = useReducedMotion() ?? false;
  const progress = (value ?? 0) / 100;
  return (
    <div
      role="img"
      aria-label={value === null ? t("Noch kein Score") : t("Score {value} von 100", { value })}
      className="relative flex-none"
      style={{ width: SIZE, height: SIZE }}
    >
      <svg width={SIZE} height={SIZE} className="-rotate-90" aria-hidden="true">
        <circle
          cx={SIZE / 2}
          cy={SIZE / 2}
          r={RADIUS}
          fill="none"
          strokeWidth={STROKE}
          stroke="var(--control-track)"
        />
        {progress > 0 && (
          <motion.circle
            cx={SIZE / 2}
            cy={SIZE / 2}
            r={RADIUS}
            fill="none"
            strokeWidth={STROKE}
            strokeLinecap="round"
            stroke="var(--accent)"
            initial={{ pathLength: reduced ? progress : 0 }}
            animate={{ pathLength: progress }}
            transition={{ duration: reduced ? 0 : 0.9, ease: [0.16, 1, 0.3, 1] }}
          />
        )}
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center">
        <span className="text-3xl leading-none font-semibold tracking-[-0.03em] tabular-nums">
          {value ?? "–"}
        </span>
        <span className="mt-0.5 text-[11px] text-muted">{t("von 100")}</span>
      </div>
    </div>
  );
}
