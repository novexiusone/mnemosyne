import { useState } from "react";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { evaluateTypein } from "@/lib/answer";
import { useI18n } from "@/features/settings/i18n";
import { MarkdownView } from "@/components/markdown";
import { Alert } from "@/components/arc/alert/alert";
import { Badge } from "@/components/arc/badge/badge";
import { Button } from "@/components/arc/button/button";
import { Input } from "@/components/arc/input/input";
import { HintReveal } from "@/features/review/hint-reveal";
import { OcclusionReview } from "@/features/review/occlusion-review";
import type { NoteFields } from "./use-note-form";

/** The header of the card in preview mode, including paging for notes with several cards. */
export function PreviewHeader({
  position,
  count,
  onMove,
}: {
  position: number;
  count: number;
  onMove: (step: number) => void;
}) {
  const { t } = useI18n();
  return (
    <div className="flex min-w-0 flex-1 items-center gap-2.5 pl-3.5">
      <Badge tone="info" pill>
        {t("Neu")}
      </Badge>
      {count > 1 && (
        <div className="flex items-center gap-0.5 text-[13px] tabular-nums text-secondary">
          <Button
            variant="ghost"
            size="sm"
            aria-label={t("Vorherige Karte")}
            onClick={() => onMove(-1)}
          >
            <ChevronLeft size={15} strokeWidth={1.75} aria-hidden="true" />
          </Button>
          {t("Karte {number} von {count}", { number: position + 1, count })}
          <Button
            variant="ghost"
            size="sm"
            aria-label={t("Nächste Karte")}
            onClick={() => onMove(1)}
          >
            <ChevronRight size={15} strokeWidth={1.75} aria-hidden="true" />
          </Button>
        </div>
      )}
    </div>
  );
}

/** One card as it appears while learning. Mount it with a per-card key to reset it. */
export function CardPreview({ fields, cardIndex }: { fields: NoteFields; cardIndex: number }) {
  const { t } = useI18n();
  const [revealed, setRevealed] = useState(false);
  const [typed, setTyped] = useState("");
  const { kind, front, back } = fields;
  const flipped = kind === "reversed" && cardIndex === -1;
  const question = flipped ? back : front;
  const answer = flipped ? front : back;
  const correct = evaluateTypein(back, typed, fields.caseSensitive, fields.ignoreWhitespace);
  return (
    <div className="flex flex-1 flex-col gap-4 px-10 pb-7 pt-5">
      <div className="flex flex-1 flex-col justify-center gap-5">
        {kind === "image_occlusion" ? (
          <div className="self-center">
            <OcclusionReview
              front={front}
              occlusions={fields.occlusions}
              activeIndex={cardIndex}
              revealed={revealed}
            />
          </div>
        ) : (
          <MarkdownView
            content={question}
            clozeIndex={kind === "cloze" ? cardIndex : 0}
            revealed={revealed}
            className="text-balance text-center text-2xl font-medium leading-[1.35]"
          />
        )}
        {kind === "typein" && !revealed && (
          <Input
            label={t("Antwort")}
            value={typed}
            onChange={(event) => setTyped(event.target.value)}
          />
        )}
        {!revealed && <HintReveal hint={fields.hint} />}
        {revealed && kind === "typein" && (
          <Alert
            tone={correct ? "success" : "danger"}
            title={t(correct ? "Richtig" : "Noch nicht richtig")}
          >
            {t("Richtige Antwort")}: {answer}
          </Alert>
        )}
        {revealed && kind !== "typein" && answer && (
          <div className="border-t border-border pt-5">
            <MarkdownView content={answer} className="text-center text-lg" />
          </div>
        )}
      </div>
      <div className="flex justify-center">
        {revealed ? (
          <Button variant="ghost" onClick={() => setRevealed(false)}>
            {t("Antwort verbergen")}
          </Button>
        ) : (
          <Button onClick={() => setRevealed(true)}>
            {t(kind === "typein" ? "Antwort prüfen" : "Antwort zeigen")}
          </Button>
        )}
      </div>
    </div>
  );
}
