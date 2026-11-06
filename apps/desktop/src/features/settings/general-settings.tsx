import { useTheme } from "@/components/theme-provider";
import { useI18n, type Language } from "@/features/settings/i18n";
import { SettingsGroup } from "@/features/settings/settings-group";
import SegmentedControl from "@/components/arc/segmented-control/segmented-control";

/** Language and theme apply at once; the settings form saves them along with everything else. */
export function GeneralSettings() {
  const { theme, setTheme } = useTheme();
  const { language, setLanguage, t } = useI18n();
  return (
    <SettingsGroup title={t("Darstellung")}>
      <Choice label={t("Sprache")}>
        <SegmentedControl
          className="quiet-switch"
          label={t("Sprache")}
          value={language}
          onValueChange={(value) => setLanguage(value as Language)}
          options={[
            { value: "de", label: t("Deutsch") },
            { value: "en", label: t("Englisch") },
          ]}
        />
      </Choice>
      <Choice label={t("Farbschema")}>
        <SegmentedControl
          className="quiet-switch"
          label={t("Farbschema")}
          value={theme}
          onValueChange={(value) => setTheme(value as "light" | "dark")}
          options={[
            { value: "light", label: t("Hell") },
            { value: "dark", label: t("Dunkel") },
          ]}
        />
      </Choice>
    </SettingsGroup>
  );
}

function Choice({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="flex items-center justify-between gap-4">
      <span className="text-[13px] font-medium">{label}</span>
      {children}
    </div>
  );
}
