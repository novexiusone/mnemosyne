import { useI18n } from "@/features/settings/i18n";
import { SettingsGroup } from "@/features/settings/settings-group";
import { NumberField } from "@/components/arc/number-field/number-field";
import type { Settings } from "@/lib/types";

export function LearningSettings({
  settings,
  onChange,
}: {
  settings: Settings;
  onChange: (patch: Partial<Settings>) => void;
}) {
  const { language, t } = useI18n();
  const locale = language === "de" ? "de-DE" : "en-US";
  return (
    <SettingsGroup title={t("Lernen & FSRS")}>
      <div className="grid gap-5 sm:grid-cols-2">
        <NumberField
          stepLabels={{ increase: t("{label} erhöhen"), decrease: t("{label} verringern") }}
          label={t("Neue Karten pro Tag")}
          description={t("Standard für neue Decks. Das Limit kann pro Deck abweichen.")}
          value={settings.new_cards_per_day}
          onValueChange={(value) => onChange({ new_cards_per_day: value })}
          min={0}
          max={9999}
          locale={locale}
        />
        <NumberField
          stepLabels={{ increase: t("{label} erhöhen"), decrease: t("{label} verringern") }}
          label={t("Ziel-Retention")}
          description={t(
            "Höhere Werte verbessern die Erinnerung, erzeugen aber mehr Wiederholungen.",
          )}
          value={Math.round(settings.desired_retention * 100)}
          onValueChange={(value) => onChange({ desired_retention: value / 100 })}
          min={50}
          max={99}
          suffix=" %"
          locale={locale}
        />
      </div>
    </SettingsGroup>
  );
}
