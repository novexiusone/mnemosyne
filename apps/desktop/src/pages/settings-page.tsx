import { useState, type ReactNode } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { ArrowLeft } from "lucide-react";
import { api, errorMessage, syncAiConfig } from "@/lib/tauri";
import type { Settings } from "@/lib/types";
import { useData } from "@/hooks/use-data";
import { useTheme } from "@/components/theme-provider";
import { useI18n } from "@/features/settings/i18n";
import { GeneralSettings } from "@/features/settings/general-settings";
import { LearningSettings } from "@/features/settings/learning-settings";
import { AiSettings } from "@/features/settings/ai-settings";
import { ImportExportSettings } from "@/features/settings/import-export-settings";
import { McpSettings } from "@/features/settings/mcp-settings";
import { NotificationSettings } from "@/features/settings/notification-settings";
import { AccountSettings } from "@/features/settings/account-settings";
import { isSettingsTab, type SettingsTab } from "@/features/settings/settings-tab-list";
import { SettingsPanel, SettingsTabs } from "@/features/settings/settings-tabs";
import { Button } from "@/components/arc/button/button";
import { Alert } from "@/components/arc/alert/alert";
import { Skeleton } from "@/components/arc/skeleton/skeleton";

const defaults: Settings = {
  new_cards_per_day: 20,
  desired_retention: 0.9,
  theme: "light",
  language: "de",
  ai_base_url: "https://api.openai.com/v1",
  ai_model: "gpt-4o-mini",
  ai_prompt: "",
  sync_base_url: "http://127.0.0.1:4100",
  notifications_enabled: false,
  notification_hour: 18,
  notification_minute: 0,
  notification_skip_weekends: false,
};

export function SettingsPage() {
  const { data: saved, loading } = useData(api.settings, defaults);
  const { t } = useI18n();
  if (loading)
    return (
      <SettingsLayout>
        <Skeleton label={t("Einstellungen werden geladen …")} lines={8} />
      </SettingsLayout>
    );
  return <SettingsForm key={JSON.stringify(saved)} saved={saved} />;
}

function SettingsForm({ saved }: { saved: Settings }) {
  const { theme } = useTheme();
  const { language, t } = useI18n();
  const location = useLocation();
  const navigate = useNavigate();
  const [settings, setSettings] = useState(saved);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const hashTab = location.hash.slice(1);
  const tab: SettingsTab = isSettingsTab(hashTab) ? hashTab : "general";
  const update = (patch: Partial<Settings>) => setSettings((current) => ({ ...current, ...patch }));

  async function saveSettings() {
    setBusy(true);
    setError("");
    setMessage("");
    try {
      const updated = await api.updateSettings({ ...settings, theme, language });
      setSettings(updated);
      await api.syncNotifications();
      void syncAiConfig(updated.sync_base_url).catch(() => undefined);
      setMessage(t("Einstellungen gespeichert."));
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  return (
    <SettingsLayout>
      <SettingsTabs
        value={tab}
        onValueChange={(value) => navigate({ hash: value }, { replace: true })}
      >
        <SettingsPanel value="general">
          <GeneralSettings />
        </SettingsPanel>
        <SettingsPanel value="learning">
          <LearningSettings settings={settings} onChange={update} />
        </SettingsPanel>
        <SettingsPanel value="notifications">
          <NotificationSettings settings={settings} onChange={update} />
        </SettingsPanel>
        <SettingsPanel value="account">
          <AccountSettings settings={settings} onChange={update} />
        </SettingsPanel>
        <SettingsPanel value="ai">
          <AiSettings settings={settings} onChange={update} />
        </SettingsPanel>
        <SettingsPanel value="mcp">
          <McpSettings />
        </SettingsPanel>
        <SettingsPanel value="import-export">
          <ImportExportSettings />
        </SettingsPanel>
        {tab !== "import-export" && tab !== "mcp" && (
          <div className="flex flex-col gap-4">
            {error && (
              <Alert tone="danger" title={t("Fehler")}>
                {t(error)}
              </Alert>
            )}
            {message && <Alert tone="success" title={message} />}
            <div className="flex justify-end">
              <Button loading={busy} onClick={() => void saveSettings()}>
                {t("Einstellungen speichern")}
              </Button>
            </div>
          </div>
        )}
      </SettingsTabs>
    </SettingsLayout>
  );
}

/** Settings are a page of their own: no app sidebar, with a way back to where they were opened. */
function SettingsLayout({ children }: { children: ReactNode }) {
  const { t } = useI18n();
  const navigate = useNavigate();
  return (
    <main className="min-h-screen bg-page px-10 pb-16 pt-10">
      <div className="mx-auto flex max-w-[960px] flex-col gap-6">
        <button
          type="button"
          onClick={() => navigate(-1)}
          className="inline-flex w-fit items-center gap-1.5 text-[13px] text-muted transition-colors hover:text-foreground"
        >
          <ArrowLeft size={16} strokeWidth={1.75} aria-hidden="true" />
          {t("Zurück")}
        </button>
        <h1 className="text-2xl font-semibold">{t("Einstellungen")}</h1>
        {children}
      </div>
    </main>
  );
}
