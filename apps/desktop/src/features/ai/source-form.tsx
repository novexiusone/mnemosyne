import type { AiCardKind, Deck, DeckFolder } from "@/lib/types";
import { deckPath } from "@/features/decks/library-model";
import { useI18n } from "@/features/settings/i18n";
import { Checkbox } from "@/components/arc/checkbox/checkbox";
import { FileDropzone } from "@/components/arc/file-dropzone/file-dropzone";
import { Input } from "@/components/arc/input/input";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";
import { Select } from "@/components/arc/select/select";
import { Textarea } from "@/components/arc/textarea/textarea";
import { cn } from "@/lib/utils";
import type { Amount, SourceOptions } from "./use-deck-generator";

const AI_KINDS: { value: AiCardKind; label: string }[] = [
  { value: "basic", label: "Vorder-/Rückseite" },
  { value: "reversed", label: "Beidseitig" },
  { value: "cloze", label: "Lückentext" },
  { value: "typein", label: "Antwort tippen" },
];

function Panel({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="flex flex-col gap-3.5 rounded-panel border bg-surface px-5 py-5">
      <h2 className="text-sm font-semibold">{title}</h2>
      {children}
    </section>
  );
}

export function SourceForm({
  decks,
  folders,
  options,
  onOptionsChange,
  pasted,
  onPastedChange,
  onFilesChange,
}: {
  decks: Deck[];
  folders: DeckFolder[];
  options: SourceOptions;
  onOptionsChange: (patch: Partial<SourceOptions>) => void;
  pasted: string;
  onPastedChange: (text: string) => void;
  onFilesChange: (files: File[]) => void;
}) {
  const { t, language } = useI18n();
  const locale = language === "de" ? "de-DE" : "en-US";
  function toggleKind(kind: AiCardKind) {
    onOptionsChange({
      kinds: options.kinds.includes(kind)
        ? options.kinds.filter((item) => item !== kind)
        : [...options.kinds, kind],
    });
  }
  return (
    <div className="flex flex-col gap-3.5">
      <Panel title={t("Material")}>
        <FileDropzone
          accept=".pdf,.txt,.md,text/plain,text/markdown,application/pdf"
          multiple
          maxFiles={10}
          label={t("PDF, Text oder Markdown")}
          description={t("Dateien hierher ziehen oder auswählen. Der Text wird lokal extrahiert.")}
          note={t(".pdf, .txt oder .md, bis zu 10 Dateien")}
          dropLabel={t("Zum Hinzufügen loslassen")}
          labels={{
            remove: t("Entfernen"),
            removeFile: t("{name} entfernen"),
            list: t("Dateien"),
            tooLarge: t("Die Datei ist größer als {size}"),
            notAccepted: t("{name} hat keinen erlaubten Dateityp."),
            someNotAccepted: t(
              "Einige Dateien wurden nicht hinzugefügt, weil ihr Typ nicht erlaubt ist.",
            ),
            tooMany: t("Du kannst bis zu {count} Dateien hinzufügen."),
          }}
          onFilesChange={onFilesChange}
        />
        <Textarea
          label={t("Oder Text einfügen")}
          description={`${pasted.length.toLocaleString(locale)} ${t("Zeichen")}`}
          rows={3}
          value={pasted}
          onChange={(event) => onPastedChange(event.target.value)}
        />
      </Panel>
      <Panel title={t("Wohin")}>
        <SegmentedControl
          className="quiet-switch"
          label={t("Zieldeck")}
          value={options.newDeck ? "new" : "existing"}
          onValueChange={(value) => onOptionsChange({ newDeck: value === "new" })}
          options={[
            { value: "new", label: t("Neues Deck") },
            { value: "existing", label: t("Vorhandenes Deck") },
          ]}
        />
        {options.newDeck ? (
          <Input
            label={t("Name des Decks")}
            placeholder={t("Name schlägt die KI vor")}
            value={options.deckName}
            onChange={(event) => onOptionsChange({ deckName: event.target.value })}
          />
        ) : (
          <Select
            label={t("Deck")}
            value={options.deckId}
            onValueChange={(deckId) => onOptionsChange({ deckId })}
            placeholder={t("Deck auswählen")}
            options={decks.map((deck) => ({ value: deck.id, label: deckPath(deck, folders) }))}
          />
        )}
      </Panel>
      <Panel title={t("Karten")}>
        <div className="flex flex-col gap-2">
          <span className="text-xs font-medium text-muted">{t("Kartentypen")}</span>
          <div className="flex flex-wrap gap-1.5">
            {AI_KINDS.map(({ value, label }) => {
              const active = options.kinds.includes(value);
              return (
                <button
                  key={value}
                  type="button"
                  aria-pressed={active}
                  onClick={() => toggleKind(value)}
                  className={cn(
                    "h-8 rounded-control border px-3 text-[13px] font-medium transition-colors",
                    active
                      ? "border-transparent bg-accent-subtle text-accent"
                      : "border-border text-secondary hover:bg-surface-hover",
                  )}
                >
                  {t(label)}
                </button>
              );
            })}
          </div>
        </div>
        <SegmentedControl
          className="quiet-switch"
          label={t("Anzahl")}
          value={options.amount}
          onValueChange={(value) => onOptionsChange({ amount: value as Amount })}
          options={[
            { value: "auto", label: t("Automatisch") },
            { value: "10", label: "10" },
            { value: "25", label: "25" },
            { value: "50", label: "50" },
          ]}
        />
        <Input
          label={t("Schwerpunkt (optional)")}
          placeholder={t("Zum Beispiel: nur Routing und Schicht 3")}
          value={options.focus}
          onChange={(event) => onOptionsChange({ focus: event.target.value })}
        />
        <Checkbox
          label={t("Hinweise mit erzeugen")}
          checked={options.withHints}
          onCheckedChange={(checked) => onOptionsChange({ withHints: checked === true })}
        />
      </Panel>
    </div>
  );
}
