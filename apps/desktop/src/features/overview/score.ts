import { api } from "@/lib/tauri";
import { recallProbabilities } from "@/lib/scheduler";

const MEMORY_WEIGHT = 0.6;
const PUNCTUALITY_WEIGHT = 0.25;
const CONSISTENCY_WEIGHT = 0.15;

/** The 0-100 score and the parts it is weighted from, calculated like in the mobile app. */
export interface MemoryScore {
  value: number;
  /** Mean recall probability relative to the desired retention, 0-1. */
  memory: number;
  /** Share of learned cards that are not overdue since yesterday or longer, 0-1. */
  punctuality: number;
  activeDays: number;
  windowDays: number;
  /** Difference to the score about a week ago; null without history. */
  weeklyChange: number | null;
}

export type ScoreLevel = { title: string; message: string };

export function levelFor(score: number): ScoreLevel {
  if (score >= 85)
    return {
      title: "Hervorragend",
      message: "Dein Wissen sitzt. Bleib dran, damit es so bleibt.",
    };
  if (score >= 70)
    return {
      title: "Gut in Form",
      message: "Dein Gedächtnis hält. Eine Runde heute bringt dich Richtung 85.",
    };
  if (score >= 50)
    return {
      title: "Ausbaufähig",
      message: "Ein paar Runden in Folge heben deinen Score spürbar.",
    };
  return {
    title: "Zeit zum Wiederholen",
    message: "Fang mit den fälligen Karten an, sie bringen am meisten.",
  };
}

/** Calculates the current score and records it as today's snapshot; null until a card was reviewed. */
export async function loadScore(): Promise<MemoryScore | null> {
  const [{ cards, active_days, window_days }, settings] = await Promise.all([
    api.scoreInputs(),
    api.settings(),
  ]);
  if (!cards.length) return null;
  const now = Date.now();
  const retention = settings.desired_retention;
  const recalls = await recallProbabilities(cards, now, retention);
  const meanRecall = recalls.reduce((sum, recall) => sum + recall, 0) / cards.length;
  const memory = Math.min(1, meanRecall / retention);
  const today = new Date(now).setHours(0, 0, 0, 0);
  const overdue = cards.filter((card) => card.due < today).length;
  const punctuality = 1 - overdue / cards.length;
  const value = Math.round(
    100 *
      (MEMORY_WEIGHT * memory +
        PUNCTUALITY_WEIGHT * punctuality +
        (CONSISTENCY_WEIGHT * active_days) / window_days),
  );
  return {
    value,
    memory,
    punctuality,
    activeDays: active_days,
    windowDays: window_days,
    weeklyChange: await api.recordScore(value),
  };
}
