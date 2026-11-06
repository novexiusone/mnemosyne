import { useState } from "react";
import { open, save } from "@tauri-apps/plugin-dialog";
import { Download, FileUp, Upload } from "lucide-react";
import { api, errorMessage, notifyDataChanged } from "@/lib/tauri";
import type { ImportSummary } from "@/lib/types";
import { useData } from "@/hooks/use-data";
import { useI18n } from "@/features/settings/i18n";
import { Button } from "@/components/arc/button/button";
import { Select } from "@/components/arc/select/select";
import { Badge } from "@/components/arc/badge/badge";
import { Alert } from "@/components/arc/alert/alert";

/** Radix Select cannot hold an empty value, so "keep original decks" and "all decks" use this. */
const ALL = "all";

export function ImportExportSettings() {
  const { data: decks } = useData(api.listDecks, []);
  const { t } = useI18n();
  const [path, setPath] = useState("");
  const [preview, setPreview] = useState<ImportSummary | null>(null);
  const [target, setTarget] = useState(ALL);
  const [exportDeck, setExportDeck] = useState(ALL);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  async function chooseApkg() {
    setError("");
    setMessage("");
    const selected = await open({
      multiple: false,
      filters: [{ name: t("Anki-Deck-Paket"), extensions: ["apkg"] }],
    });
    if (!selected) return;
    setPath(selected);
    setPreview(null);
    try {
      setPreview(await api.inspectApkg(selected));
    } catch (reason) {
      setError(errorMessage(reason));
    }
  }

  async function importDeck() {
    if (!path) return;
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const result = await api.importApkg(path, target === ALL ? undefined : target);
      setMessage(
        t("{notes} Notizen und {cards} Lernkarten importiert.", {
          notes: result.notes,
          cards: result.cards,
        }),
      );
      setPreview(null);
      setPath("");
      notifyDataChanged();
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  async function exportCsv() {
    setError("");
    setMessage("");
    const scope = exportDeck === ALL ? undefined : exportDeck;
    const path = await save({
      defaultPath: scope ? "mnemosyne-deck.csv" : "mnemosyne-cards.csv",
      filters: [{ name: "CSV", extensions: ["csv"] }],
    });
    if (!path) return;
    try {
      const count = await api.exportCsv(path, scope);
      setMessage(t("{count} Karten erfolgreich als UTF-8-CSV exportiert.", { count }));
    } catch (reason) {
      setError(errorMessage(reason));
    }
  }

  return (
    <div className="flex flex-col gap-4">
      <p className="px-1 text-[13px] text-muted">
        {t("Deine Dateien werden lokal verarbeitet und nicht an einen Server gesendet.")}
      </p>
      <div className="flex flex-col divide-y divide-border-subtle rounded-panel border bg-background">
        <div className="flex flex-col gap-4 p-5">
          <div className="flex items-start justify-between gap-4">
            <div className="flex flex-col gap-0.5">
              <h3 className="text-[13px] font-medium">{t("Aus Anki importieren")}</h3>
              <p className="text-xs text-muted">
                {t("Decks, Basic-/Cloze-Notizen, Tags und Medien aus einer .apkg-Datei.")}
              </p>
            </div>
            <Button variant="secondary" size="sm" onClick={() => void chooseApkg()}>
              <FileUp size={16} strokeWidth={1.75} aria-hidden="true" />
              {t(path ? "Andere Datei wählen" : "Datei wählen")}
            </Button>
          </div>
          {path && (
            <p className="truncate text-xs text-muted" title={path}>
              {path.split("/").pop()}
            </p>
          )}
          {preview && (
            <div className="flex flex-col gap-3">
              <div className="flex flex-wrap gap-2">
                <Badge tone="success" dot>
                  {t("Datei gelesen")}
                </Badge>
                <Badge>
                  {preview.decks} {t("Decks")}
                </Badge>
                <Badge>
                  {preview.notes} {t("Notizen")}
                </Badge>
                <Badge>
                  {preview.cards} {t("Karten")}
                </Badge>
              </div>
              {preview.warnings.map((warning) => (
                <Alert key={warning} tone="warning" title={t("Warnung")}>
                  {warning}
                </Alert>
              ))}
              <div className="flex items-end gap-3">
                <div className="flex-1">
                  <Select
                    label={t("Ziel")}
                    value={target}
                    onValueChange={setTarget}
                    options={[
                      { value: ALL, label: t("Original-Decks übernehmen") },
                      ...decks.map((deck) => ({
                        value: deck.id,
                        label: t("In „{name}“ importieren", { name: deck.name }),
                      })),
                    ]}
                  />
                </div>
                <Button loading={busy} onClick={() => void importDeck()}>
                  <Upload size={16} strokeWidth={1.75} aria-hidden="true" />
                  {t("Import starten")}
                </Button>
              </div>
            </div>
          )}
        </div>
        <div className="flex flex-col gap-4 p-5">
          <div className="flex flex-col gap-0.5">
            <h3 className="text-[13px] font-medium">{t("Als CSV exportieren")}</h3>
            <p className="text-xs text-muted">
              {t(
                "Front, Back, Kartentyp, Cloze-Index und Tags als UTF-8-CSV. Medien sind nur verlinkt; für vollständige Anki-Übernahmen eignet sich APKG.",
              )}
            </p>
          </div>
          <div className="flex items-end gap-3">
            <div className="flex-1">
              <Select
                label={t("Umfang")}
                value={exportDeck}
                onValueChange={setExportDeck}
                options={[
                  { value: ALL, label: t("Alle Decks") },
                  ...decks.map((deck) => ({ value: deck.id, label: deck.name })),
                ]}
              />
            </div>
            <Button variant="secondary" onClick={() => void exportCsv()}>
              <Download size={16} strokeWidth={1.75} aria-hidden="true" />
              {t("Exportieren")}
            </Button>
          </div>
        </div>
      </div>
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
      {message && <Alert tone="success" title={message} />}
    </div>
  );
}
