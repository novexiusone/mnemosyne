import { useCallback, useEffect, useRef, useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import { Pencil } from "lucide-react";
import { api, errorMessage, notifyDataChanged } from "@/lib/tauri";
import { previewReviews, reviewCard, schedulingFromCard, type Grade } from "@/lib/scheduler";
import type { CardView } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { SessionHeader } from "@/features/review/session-header";
import { RatingBar } from "@/features/review/rating-bar";
import { ratings } from "@/features/review/ratings";
import { SessionSummary } from "@/features/review/session-summary";
import { Button } from "@/components/arc/button/button";
import { Badge, type BadgeTone } from "@/components/arc/badge/badge";
import { Alert } from "@/components/arc/alert/alert";
import { Skeleton } from "@/components/arc/skeleton/skeleton";
import { ScrollArea } from "@/components/arc/scroll-area/scroll-area";
import { MarkdownView } from "@/components/markdown";
import { Input } from "@/components/arc/input/input";
import { evaluateTypein } from "@/lib/answer";
import { HintReveal } from "@/features/review/hint-reveal";
import { OcclusionReview } from "@/features/review/occlusion-review";

const stateBadges: Record<number, { label: string; tone: BadgeTone }> = {
  0: { label: "Neu", tone: "info" },
  1: { label: "Lernen", tone: "danger" },
  2: { label: "Fällig", tone: "success" },
  3: { label: "Lernen", tone: "danger" },
};

export function ReviewPage() {
  const { deckId } = useParams();
  const navigate = useNavigate();
  const { t } = useI18n();
  const [queue, setQueue] = useState<CardView[]>([]);
  const [retention, setRetention] = useState(0.9);
  const [revealedId, setRevealedId] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [results, setResults] = useState<Map<number, number>>(new Map());
  const [typedAnswer, setTypedAnswer] = useState("");
  const [correct, setCorrect] = useState<boolean | null>(null);
  const [total, setTotal] = useState(0);
  const [intervals, setIntervals] = useState<Map<number, number>>(new Map());
  const shownAt = useRef(0);
  const current = queue[0] as CardView | undefined;
  const revealed = current ? revealedId === current.id : false;
  const reviewed = [...results.values()].reduce((sum, count) => sum + count, 0);
  const exitTo = deckId ? `/decks/${deckId}` : "/";

  const load = useCallback(async () => {
    try {
      const [cards, settings] = await Promise.all([api.reviewQueue(deckId), api.settings()]);
      setQueue(cards);
      setTotal(cards.length);
      setResults(new Map());
      setRetention(settings.desired_retention);
      setRevealedId(null);
      setTypedAnswer("");
      setCorrect(null);
      setError("");
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setLoading(false);
    }
  }, [deckId]);
  useEffect(() => {
    void Promise.resolve().then(load);
  }, [load]);

  useEffect(() => {
    shownAt.current = Date.now();
    if (!current) return;
    void previewReviews(current, retention)
      .then((items) => setIntervals(new Map(items.map((item) => [item.rating, item.due]))))
      .catch((reason) => setError(errorMessage(reason)));
  }, [current, retention]);

  const reveal = useCallback(() => {
    if (!current) return;
    if (current.kind === "typein") {
      setCorrect(
        evaluateTypein(
          current.back,
          typedAnswer,
          current.case_sensitive ?? true,
          current.ignore_whitespace ?? true,
        ),
      );
    }
    setRevealedId(current.id);
  }, [current, typedAnswer]);

  const grade = useCallback(
    async (rating: Grade) => {
      if (!current || !revealed || busy) return;
      setBusy(true);
      setError("");
      try {
        const previous = schedulingFromCard(current);
        const result = await reviewCard(current, rating, retention);
        const updated = await api.recordReview(
          current.id,
          rating,
          Date.now() - shownAt.current,
          previous,
          result.next,
          result.reviewedAt,
        );
        const requeued = result.next.due <= Date.now() + 1000;
        setQueue((items) => [...items.slice(1), ...(requeued ? [updated] : [])]);
        if (requeued) setTotal((count) => count + 1);
        setResults((counts) => new Map(counts).set(rating, (counts.get(rating) ?? 0) + 1));
        setRevealedId(null);
        setTypedAnswer("");
        setCorrect(null);
        setIntervals(new Map());
        notifyDataChanged();
      } catch (reason) {
        setError(errorMessage(reason));
      } finally {
        setBusy(false);
      }
    },
    [current, revealed, busy, retention],
  );

  useEffect(() => {
    function onKeyDown(event: KeyboardEvent) {
      const target = event.target as HTMLElement;
      if (["INPUT", "TEXTAREA", "SELECT"].includes(target.tagName) || target.isContentEditable) {
        if (event.key === "Enter" && !revealed) {
          event.preventDefault();
          reveal();
        }
        return;
      }
      if (event.key === "Escape") return navigate(exitTo);
      if (event.key.toLowerCase() === "e" && current)
        return navigate(`/cards/${current.note_id}/edit`);
      if ((event.key === " " || event.key === "Enter") && target.tagName !== "BUTTON") {
        event.preventDefault();
        if (!revealed) reveal();
      }
      const rating = ratings.find((item) => item.key === event.key);
      if (rating && revealed) {
        event.preventDefault();
        void grade(rating.rating);
      }
    }
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [revealed, grade, reveal, current, navigate, exitTo]);

  const badge = current ? stateBadges[current.state] : undefined;
  const question =
    current?.kind === "reversed" && current.cloze_index === -1 ? current.back : current?.front;
  const answer =
    current?.kind === "reversed" && current.cloze_index === -1 ? current.front : current?.back;

  return (
    <div className="flex min-h-screen flex-col bg-page">
      <SessionHeader
        title={current?.deck_name ?? t("Wiederholung")}
        exitTo={exitTo}
        queue={queue}
        done={reviewed}
        total={Math.max(total, reviewed)}
      />
      <main className="flex flex-1 flex-col items-center justify-center gap-8 px-4 pb-12 pt-6">
        {loading ? (
          <div className="w-full max-w-[720px]">
            <Skeleton label={t("Wiederholung wird vorbereitet …")} lines={5} />
          </div>
        ) : !current ? (
          <SessionSummary
            results={results}
            exitTo={exitTo}
            exitLabel={t(deckId ? "Zum Deck" : "Zur Übersicht")}
            onRestart={() => {
              setLoading(true);
              void load();
            }}
          />
        ) : (
          <>
            <article
              key={current.id + reviewed}
              aria-live="polite"
              className="animate-card-in flex min-h-[400px] w-full max-w-[720px] flex-col gap-6 rounded-panel border bg-surface px-14 py-12 shadow-[var(--shadow-raised)]"
            >
              <div className="flex items-center justify-between gap-3">
                <span className="flex items-center gap-2">
                  {badge && (
                    <Badge tone={badge.tone} pill>
                      {t(badge.label)}
                    </Badge>
                  )}
                  {current.kind === "cloze" && (
                    <Badge pill>
                      {t("Lücke")} c{current.cloze_index}
                    </Badge>
                  )}
                </span>
                <Link
                  to={`/cards/${current.note_id}/edit`}
                  aria-label={t("Karte bearbeiten")}
                  className="flex size-9 items-center justify-center rounded-control text-muted transition-colors hover:bg-surface-hover hover:text-foreground"
                >
                  <Pencil size={16} strokeWidth={1.5} aria-hidden="true" />
                </Link>
              </div>
              <ScrollArea className="flex-1" maxHeight="56vh">
                <div className="flex min-h-[220px] flex-col justify-center gap-6">
                  {current.kind === "image_occlusion" ? (
                    <OcclusionReview
                      front={question ?? ""}
                      occlusions={current.occlusions ?? []}
                      activeIndex={current.cloze_index}
                      revealed={revealed}
                    />
                  ) : (
                    <MarkdownView
                      content={question ?? ""}
                      clozeIndex={current.cloze_index}
                      revealed={revealed}
                      className="text-balance text-center text-2xl font-medium leading-[1.35]"
                    />
                  )}
                  {current.kind === "typein" && !revealed && (
                    <Input
                      label={t("Antwort")}
                      value={typedAnswer}
                      onChange={(event) => setTypedAnswer(event.target.value)}
                      onKeyDown={(event) => {
                        if (event.key === "Enter") {
                          event.preventDefault();
                          reveal();
                        }
                      }}
                      autoFocus
                    />
                  )}
                  {!revealed && <HintReveal key={current.id} hint={current.hint} />}
                  {revealed && current.kind === "typein" && correct !== null && (
                    <Alert
                      tone={correct ? "success" : "danger"}
                      title={t(correct ? "Richtig" : "Noch nicht richtig")}
                    >
                      {t("Richtige Antwort")}: {answer}
                    </Alert>
                  )}
                  {revealed && current.kind !== "typein" && answer && (
                    <div className="border-t border-border pt-6">
                      <MarkdownView content={answer} className="text-center text-lg" />
                    </div>
                  )}
                </div>
              </ScrollArea>
            </article>
            {revealed ? (
              <RatingBar
                intervals={intervals}
                disabled={busy}
                onRate={(rating) => void grade(rating)}
              />
            ) : (
              <Button size="lg" onClick={reveal}>
                {t("Antwort zeigen")}
                <kbd className="border-0 bg-accent-foreground/20 text-accent-foreground">
                  {t("Leertaste")}
                </kbd>
              </Button>
            )}
            {error && (
              <div className="w-full max-w-[720px]">
                <Alert tone="danger" title={t("Fehler")}>
                  {t(error)}
                </Alert>
              </div>
            )}
          </>
        )}
      </main>
      <footer className="flex flex-wrap justify-center gap-5 px-6 pb-6 text-xs text-muted">
        <span>
          <kbd>{t("Leertaste")}</kbd> {t("aufdecken")}
        </span>
        <span>
          <kbd>1–4</kbd> {t("bewerten")}
        </span>
        <span>
          <kbd>E</kbd> {t("bearbeiten")}
        </span>
        <span>
          <kbd>Esc</kbd> {t("beenden")}
        </span>
      </footer>
    </div>
  );
}
