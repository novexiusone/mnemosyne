import { ArrowRight } from "lucide-react";
import type { CardKind } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { CARD_KINDS } from "./card-kinds";

/** Chooses the card type and explains what it does while learning. */
export function KindPicker({
  value,
  onChange,
}: {
  value: CardKind;
  onChange: (kind: CardKind) => void;
}) {
  const { t } = useI18n();
  const guide = CARD_KINDS.find((kind) => kind.value === value) ?? CARD_KINDS[0];
  return (
    <div className="flex flex-col gap-2.5">
      <SegmentedControl
        className="quiet-switch"
        label={t("Kartentyp")}
        value={value}
        onValueChange={(next) => onChange(next as CardKind)}
        options={CARD_KINDS.map((kind) => ({ value: kind.value, label: t(kind.label) }))}
      />
      <div className="flex flex-col gap-2 rounded-panel border bg-background px-4 py-3">
        <p className="text-[13px] leading-[1.45] text-secondary">{t(guide.how)}</p>
        <div className="flex flex-wrap items-center gap-2 text-[13px]">
          <span className="font-semibold text-muted">{t("Beim Lernen")}</span>
          <span className="rounded-control bg-surface-muted px-2.5 py-0.5">{t(guide.see)}</span>
          <ArrowRight size={14} strokeWidth={1.75} className="text-muted" aria-hidden="true" />
          <span className="rounded-control bg-accent-subtle px-2.5 py-0.5 text-accent">
            {t(guide.answer)}
          </span>
        </div>
      </div>
    </div>
  );
}
