import { useEffect, useState } from "react";
import { Sparkles } from "lucide-react";
import { api } from "@/lib/tauri";
import { useData } from "@/hooks/use-data";
import { useI18n } from "@/features/settings/i18n";
import { DraftCard } from "@/features/ai/draft-card";
import { SourceForm } from "@/features/ai/source-form";
import { useDeckGenerator } from "@/features/ai/use-deck-generator";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import { Input } from "@/components/arc/input/input";
import { ButtonLink } from "@/components/button-link";

export function AiPage() {
  const { data: decks } = useData(api.listDecks, []);
  const { data: folders } = useData(api.listFolders, []);
  const { t } = useI18n();
  const generator = useDeckGenerator();
  const { options, drafts, error, busy } = generator;
  const [hasKey, setHasKey] = useState(true);
  const kept = drafts.filter((draft) => draft.selected).length;
  const updateOptions = (patch: Partial<typeof options>) =>
    generator.setOptions((current) => ({ ...current, ...patch }));
  const hasTarget = options.newDeck || Boolean(options.deckId);

  useEffect(() => {
    void api
      .hasAiApiKey()
      .then(setHasKey)
      .catch(() => undefined);
  }, []);

  const errorAlert = error && (
    <Alert tone="danger" title={t("Fehler")}>
      {t(error)}
    </Alert>
  );

  if (!generator.reviewing)
    return (
      <div className="mx-auto flex w-full max-w-[760px] flex-col gap-[18px]">
        <header className="flex flex-col gap-1">
          <h1 className="text-2xl font-semibold">{t("Deck mit KI erstellen")}</h1>
          <p className="text-[13px] text-secondary">
            {t(
              "Gib dein Material hinein und prüfe danach die Entwürfe. Gespeichert wird nur, was du behältst.",
            )}
          </p>
        </header>
        {!hasKey && (
          <Alert tone="warning" title={t("API-Schlüssel fehlt")}>
            <span className="flex items-center justify-between gap-4">
              {t("Für die Generierung wird ein API-Schlüssel benötigt.")}
              <ButtonLink to="/settings" size="sm">
                {t("Einrichten")}
              </ButtonLink>
            </span>
          </Alert>
        )}
        <SourceForm
          decks={decks}
          folders={folders}
          options={options}
          onOptionsChange={updateOptions}
          pasted={generator.pasted}
          onPastedChange={generator.setPasted}
          onFilesChange={(files) => void generator.readFiles(files)}
        />
        {errorAlert}
        <footer className="flex flex-wrap items-center gap-3">
          <span className="flex-[1_1_260px] text-[13px] text-muted">
            {t("Dein Material wird an deine eingestellte KI-API gesendet.")}
          </span>
          <Button
            loading={busy}
            disabled={
              !generator.material.trim() ||
              !options.kinds.length ||
              !hasTarget ||
              !hasKey ||
              generator.readingFiles
            }
            onClick={() => void generator.generate()}
          >
            <Sparkles size={16} strokeWidth={1.75} aria-hidden="true" />
            {t(busy ? "Entwürfe werden erstellt …" : "Entwürfe erstellen")}
          </Button>
        </footer>
      </div>
    );

  return (
    <div className="mx-auto flex w-full max-w-[860px] flex-col gap-[18px]">
      <header className="flex flex-wrap items-end gap-3">
        <h1 className="flex-[1_1_240px] text-2xl font-semibold">{t("Entwürfe prüfen")}</h1>
        {options.newDeck && (
          <div className="min-w-[260px]">
            <Input
              label={t("Name des neuen Decks")}
              value={options.deckName}
              onChange={(event) => updateOptions({ deckName: event.target.value })}
            />
          </div>
        )}
        <Button variant="ghost" onClick={() => generator.setReviewing(false)}>
          {t("Einstellungen ändern")}
        </Button>
      </header>
      <ul className="flex flex-col gap-2.5">
        {drafts.map((draft, index) => (
          <DraftCard
            key={draft.id}
            draft={draft}
            index={index}
            onChange={(patch) => generator.updateDraft(draft.id, patch)}
            onRemove={() => generator.removeDraft(draft.id)}
            onRewrite={() => void generator.rewrite(draft)}
            onError={generator.setError}
          />
        ))}
      </ul>
      {errorAlert}
      <footer className="flex flex-wrap items-center gap-2.5 pt-1">
        <span className="mr-auto text-[13px] tabular-nums text-muted">
          {t("{selected} von {total} behalten", { selected: kept, total: drafts.length })}
        </span>
        <Button variant="ghost" disabled={busy} onClick={() => void generator.generateMore()}>
          {t("Mehr Karten erzeugen")}
        </Button>
        <Button variant="ghost" onClick={() => generator.setReviewing(false)}>
          {t("Verwerfen")}
        </Button>
        <Button
          loading={busy}
          disabled={!kept || (options.newDeck && !options.deckName.trim())}
          onClick={() => void generator.save()}
        >
          {t("{count} Karten speichern", { count: kept })}
        </Button>
      </footer>
    </div>
  );
}
