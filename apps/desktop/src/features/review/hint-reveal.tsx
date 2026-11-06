import { useState } from "react";
import { Lightbulb } from "lucide-react";
import { useI18n } from "@/features/settings/i18n";
import { Button } from "@/components/arc/button/button";

/** Shows a card's hint on request, and nothing at all for a card without one. Mount it with a per-card key. */
export function HintReveal({ hint }: { hint: string | undefined }) {
  const { t } = useI18n();
  const [open, setOpen] = useState(false);
  if (!hint?.trim()) return null;
  if (open)
    return (
      <p className="self-center rounded-control bg-surface-muted px-3.5 py-2 text-center text-[13px] text-secondary">
        {hint}
      </p>
    );
  return (
    <div className="self-center">
      <Button type="button" variant="ghost" size="sm" onClick={() => setOpen(true)}>
        <Lightbulb size={16} strokeWidth={1.75} aria-hidden="true" />
        {t("Hinweis")}
      </Button>
    </div>
  );
}
