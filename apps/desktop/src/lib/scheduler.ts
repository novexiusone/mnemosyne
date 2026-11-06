import { DefaultScheduler, Rating, type Grade } from "ts-fsrs";
import type { CardView, SchedulingState, ScoreCard } from "./types";

type Scheduler = Awaited<ReturnType<typeof DefaultScheduler<"FSRS-7">>>;
type FsrsCard = Parameters<Scheduler["review"]>[0]["card"];
type FsrsResultCard = ReturnType<Scheduler["review"]>["card"];

let schedulerPromise: Promise<Scheduler> | undefined;
let schedulerRetention: number | undefined;

async function scheduler(retention = 0.9) {
  if (!schedulerPromise || schedulerRetention !== retention) {
    schedulerRetention = retention;
    schedulerPromise = DefaultScheduler({
      version: "FSRS-7",
      desiredRetention: retention,
      enableFuzz: false,
    });
  }
  return schedulerPromise;
}

function toFsrs(card: CardView): FsrsCard {
  return {
    cardId: card.id,
    dueAt: new Date(card.due),
    stability: card.stability,
    stabilityFast: card.stability_fast,
    difficulty: card.difficulty,
    scheduledDays: card.scheduled_days,
    learningStep: card.learning_steps,
    reps: card.reps,
    lapses: card.lapses,
    state: card.state as FsrsCard["state"],
    scheduleStatus: card.state === 0 ? "new" : card.state === 2 ? "review" : "learning",
    lastReviewAt: card.last_review ? new Date(card.last_review) : null,
  };
}

function fromFsrs(card: FsrsResultCard): SchedulingState {
  return {
    due: card.dueAt.getTime(),
    stability: card.stability,
    stability_fast: card.stabilityFast,
    difficulty: card.difficulty,
    elapsed_days: 0,
    scheduled_days: card.scheduledDays,
    learning_steps: card.learningStep,
    reps: card.reps,
    lapses: card.lapses,
    state: card.state,
    last_review: card.lastReviewAt?.getTime() ?? null,
  };
}

export function schedulingFromCard(card: CardView): SchedulingState {
  return {
    due: card.due,
    stability: card.stability,
    stability_fast: card.stability_fast,
    difficulty: card.difficulty,
    elapsed_days: card.elapsed_days,
    scheduled_days: card.scheduled_days,
    learning_steps: card.learning_steps,
    reps: card.reps,
    lapses: card.lapses,
    state: card.state,
    last_review: card.last_review,
  };
}

export async function reviewCard(card: CardView, rating: Grade, retention: number) {
  const fsrs = await scheduler(retention);
  const now = new Date();
  const result = fsrs.review({ card: toFsrs(card), grade: rating, now });
  return {
    next: fromFsrs(result.card),
    reviewedAt: now.getTime(),
  };
}

export async function previewReviews(card: CardView, retention: number) {
  const fsrs = await scheduler(retention);
  const now = new Date();
  const preview = fsrs.preview({ card: toFsrs(card), now });
  return Array.from(preview).map((item) => ({
    rating: item.grade,
    due: item.card.dueAt.getTime(),
  }));
}

export { Rating };
export type { Grade };

const MILLISECONDS_PER_DAY = 86_400_000;

/** The probability of recalling each learned card at `at`, in fractional days like the mobile scheduler. */
export async function recallProbabilities(cards: ScoreCard[], at: number, retention: number) {
  const fsrs = await scheduler(retention);
  return cards.map((card) =>
    fsrs.model.forgettingCurve(
      {
        stability: card.stability,
        stabilityFast: card.stability_fast,
        difficulty: card.difficulty,
      },
      Math.max(0, (at - (card.last_review ?? card.due)) / MILLISECONDS_PER_DAY),
    ),
  );
}
