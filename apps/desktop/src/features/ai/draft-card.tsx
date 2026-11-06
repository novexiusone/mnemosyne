import { useState } from "react";
import { Lightbulb, Pencil, RefreshCw, Trash2 } from "lucide-react";
import type { AiCardKind } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { MarkdownField } from "@/features/cards/editor/markdown-field";
import { MarkdownView } from "@/components/markdown";
import { Button } from "@/components/arc/button/button";
import { Checkbox } from "@/components/arc/checkbox/checkbox";
import { Input } from "@/components/arc/input/input";
import { TextShimmer } from "@/components/arc/text-shimmer/text-shimmer";
import { cn } from "@/lib/utils";
import type { Draft } from "./use-deck-generator";

const KIND_LABELS: Record<AiCardKind, string> = {
  basic: "Vorder-/Rückseite",
  reversed: "Beidseitig",
  cloze: "Lückentext",
  typein: "Antwort tippen",
};

/** One generated card that the user keeps, edits, rephrases or drops. */
export function DraftCard({
  draft,
  index,
  onChange,
  onRemove,
  onRewrite,
  onError,
}: {
  draft: Draft;
  index: number;
  onChange: (patch: Partial<Draft>) => void;
  onRemove: () => void;
  onRewrite: () => void;
  onError: (message: string) => void;
}) {
  const { t } = useI18n();
  const [editing, setEditing] = useState(false);
  const cloze = draft.kind === "cloze";
  return (
    <li
      className={cn(
        "flex gap-3.5 rounded-panel border bg-surface px-4 py-4 transition-opacity",
        !draft.selected && "opacity-55",
      )}
    >
      <div className="pt-0.5">
        <Checkbox
          aria-label={t("Entwurf {number} behalten", { number: index + 1 })}
          checked={draft.selected}
          onCheckedChange={(checked) => onChange({ selected: checked === true })}
        />
      </div>
      <div className="flex min-w-0 flex-1 flex-col gap-2">
        <span className="self-start rounded-control bg-surface-muted px-2 py-0.5 text-xs font-medium text-secondary">
          {t(KIND_LABELS[draft.kind])}
        </span>
        {draft.rewriting ? (
          <TextShimmer>{t("Wird neu formuliert …")}</TextShimmer>
        ) : editing ? (
          <div className="flex flex-col gap-3">
            <MarkdownField
              key={`${draft.id}-front`}
              size="md"
              label={t(cloze ? "Text mit Lücken" : "Vorderseite")}
              placeholder=""
              value={draft.front}
              onChange={(front) => onChange({ front })}
              onError={onError}
            />
            {draft.kind === "typein" ? (
              <Input
                label={t("Richtige Antwort")}
                value={draft.back}
                onChange={(event) => onChange({ back: event.target.value })}
              />
            ) : (
              !cloze && (
                <MarkdownField
                  key={`${draft.id}-back`}
                  size="md"
                  label={t("Rückseite")}
                  placeholder=""
                  value={draft.back}
                  onChange={(back) => onChange({ back })}
                  onError={onError}
                />
              )
            )}
            <Input
              label={t("Hinweis")}
              value={draft.hint}
              onChange={(event) => onChange({ hint: event.target.value })}
            />
          </div>
        ) : (
          <>
            <MarkdownView
              content={draft.front}
              clozeIndex={cloze ? 1 : 0}
              className="text-base font-medium leading-[1.4]"
            />
            {draft.back && !cloze && (
              <MarkdownView content={draft.back} className="text-[13px] text-secondary" />
            )}
            {draft.hint && (
              <span className="flex items-center gap-1.5 text-[13px] text-muted">
                <Lightbulb size={14} strokeWidth={1.75} className="flex-none" aria-hidden="true" />
                {draft.hint}
              </span>
            )}
          </>
        )}
      </div>
      <div className="flex flex-none items-start gap-0.5">
        <Button
          variant="ghost"
          size="sm"
          aria-label={t("Bearbeiten")}
          aria-pressed={editing}
          onClick={() => setEditing((current) => !current)}
        >
          <Pencil size={16} strokeWidth={1.75} aria-hidden="true" />
        </Button>
        <Button
          variant="ghost"
          size="sm"
          aria-label={t("Neu formulieren")}
          disabled={draft.rewriting}
          onClick={() => {
            setEditing(false);
            onRewrite();
          }}
        >
          <RefreshCw size={16} strokeWidth={1.75} aria-hidden="true" />
        </Button>
        <Button variant="ghost" size="sm" aria-label={t("Entwurf entfernen")} onClick={onRemove}>
          <Trash2 size={16} strokeWidth={1.75} aria-hidden="true" />
        </Button>
      </div>
    </li>
  );
}
