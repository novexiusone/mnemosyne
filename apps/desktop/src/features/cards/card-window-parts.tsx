import type { ReactNode } from "react";
import { Check } from "lucide-react";
import type { CardKind, Deck, DeckFolder } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { Button } from "@/components/arc/button/button";
import { Select } from "@/components/arc/select/select";
import { CARD_KINDS } from "./card-kinds";
import { deckOptions } from "./deck-options";

const ADD_SHORTCUT = /Mac/.test(navigator.platform) ? "⌘↩" : "Ctrl+↩";

/** Arc's select stacks its label above the control; here it stays for screen readers only. */
function InlineLabel({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="flex min-w-0 flex-1 items-center gap-2.5 [&_label]:sr-only">
      <span aria-hidden="true" className="flex-none text-[13px] font-medium text-secondary">
        {label}
      </span>
      <div className="min-w-0 flex-1">{children}</div>
    </div>
  );
}

export function CardWindowHeader({
  kind,
  onKindChange,
  deckId,
  onDeckChange,
  decks,
  folders,
  decksLoading,
}: {
  kind: CardKind;
  onKindChange: (kind: CardKind) => void;
  deckId: string;
  onDeckChange: (deckId: string) => void;
  decks: Deck[];
  folders: DeckFolder[];
  decksLoading: boolean;
}) {
  const { t } = useI18n();
  return (
    <div className="flex gap-5">
      <InlineLabel label={t("Typ")}>
        <Select
          label={t("Typ")}
          value={kind}
          onValueChange={(next) => onKindChange(next as CardKind)}
          options={CARD_KINDS.map((item) => ({ value: item.value, label: t(item.label) }))}
        />
      </InlineLabel>
      <InlineLabel label={t("Deck")}>
        <Select
          label={t("Deck")}
          value={deckId}
          onValueChange={onDeckChange}
          disabled={decksLoading && !decks.length}
          placeholder={t("Deck auswählen")}
          options={deckOptions(decks, folders, t("Leer"))}
        />
      </InlineLabel>
    </div>
  );
}

export function CardWindowFooter({
  busy,
  canAdd,
  noDecks,
  addedCount,
  onAdd,
  onClose,
}: {
  busy: boolean;
  canAdd: boolean;
  noDecks: boolean;
  addedCount: number;
  onAdd: () => void;
  onClose: () => void;
}) {
  const { t } = useI18n();
  return (
    <footer className="flex flex-none items-center gap-3 border-t border-border bg-surface px-4 py-3">
      <span role="status" className="mr-auto flex min-w-0 items-center gap-1.5 text-[13px]">
        {addedCount > 0 ? (
          <span key={addedCount} className="flex items-center gap-1.5 font-medium text-success">
            <Check size={15} strokeWidth={2.25} aria-hidden="true" />
            {t("Karte hinzugefügt")}
          </span>
        ) : noDecks ? (
          <span className="text-muted">{t("Lege zuerst ein Deck an.")}</span>
        ) : (
          <kbd className="font-sans text-xs text-muted">{ADD_SHORTCUT}</kbd>
        )}
      </span>
      <Button type="button" variant="ghost" onClick={onClose}>
        {t("Schließen")}
      </Button>
      <Button
        type="button"
        loading={busy}
        disabled={!canAdd}
        onClick={onAdd}
        className="disabled:border-border! disabled:bg-surface-muted! disabled:text-muted! disabled:opacity-100!"
      >
        {t("Hinzufügen")}
      </Button>
    </footer>
  );
}
