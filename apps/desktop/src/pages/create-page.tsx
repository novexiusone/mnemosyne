import { Card } from "@/components/arc/card/card";
import { Button } from "@/components/arc/button/button";
import { ButtonLink } from "@/components/button-link";
import { openCardWindow } from "@/features/cards/open-card-window";
import { DeckDialog } from "@/features/decks/deck-dialog";
import { useI18n } from "@/features/settings/i18n";

export function CreatePage() {
  const { t } = useI18n();
  return (
    <div className="flex max-w-[720px] flex-col gap-6">
      <h1 className="text-2xl font-semibold">{t("Was möchtest du erstellen?")}</h1>
      <div className="grid gap-4 sm:grid-cols-2">
        <Card
          title={t("Lernkarte")}
          description={t("Frage und Antwort, Lückentext, Bildlücke und mehr.")}
          action={<Button onClick={() => void openCardWindow()}>{t("Karte schreiben")}</Button>}
        />
        <Card
          title={t("Deck")}
          description={t("Ein neues Themengebiet mit eigenem Tageslimit.")}
          action={
            <DeckDialog trigger={<Button variant="secondary">{t("Deck erstellen")}</Button>} />
          }
        />
        <Card
          title={t("Deck mit KI erstellen")}
          description={t("Aus PDFs und Texten ein Deck erstellen und jeden Entwurf prüfen.")}
          action={<ButtonLink to="/ai">{t("Material hinzufügen")}</ButtonLink>}
        />
        <Card
          title={t("Anki importieren")}
          description={t("Bestehende .apkg-Sammlungen lokal übernehmen.")}
          action={<ButtonLink to="/settings#import-export">{t("Import starten")}</ButtonLink>}
        />
      </div>
    </div>
  );
}
