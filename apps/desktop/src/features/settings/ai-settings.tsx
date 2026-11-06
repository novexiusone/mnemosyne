import { useEffect, useState } from "react";
import { api, errorMessage, syncAiConfig } from "@/lib/tauri";
import { useI18n } from "@/features/settings/i18n";
import { SettingsGroup } from "@/features/settings/settings-group";
import { Button } from "@/components/arc/button/button";
import { Input } from "@/components/arc/input/input";
import { Textarea } from "@/components/arc/textarea/textarea";
import { PasswordField } from "@/components/arc/password-field/password-field";
import { Alert } from "@/components/arc/alert/alert";
import type { Settings } from "@/lib/types";

export function AiSettings({
  settings,
  onChange,
}: {
  settings: Settings;
  onChange: (patch: Partial<Settings>) => void;
}) {
  const { t } = useI18n();
  return (
    <>
      <SettingsGroup title={t("KI-Kartengenerator")}>
        <div className="grid items-start gap-5 sm:grid-cols-[1fr_200px]">
          <Input
            label={t("Basis-URL")}
            description={t("OpenAI-kompatibler Chat-Completions-Endpunkt.")}
            type="url"
            value={settings.ai_base_url}
            onChange={(event) => onChange({ ai_base_url: event.target.value })}
            placeholder="https://api.openai.com/v1"
          />
          <Input
            label={t("Modell")}
            value={settings.ai_model}
            onChange={(event) => onChange({ ai_model: event.target.value })}
          />
        </div>
        <Textarea
          label={t("Eigene Anweisungen")}
          description={t(
            "Optional. Werden bei jeder Generierung an die KI übergeben, z. B. Zielgruppe, Stil oder Schwerpunkte.",
          )}
          rows={4}
          maxLength={4000}
          value={settings.ai_prompt}
          onChange={(event) => onChange({ ai_prompt: event.target.value })}
        />
      </SettingsGroup>
      <ApiKeySettings syncBaseUrl={settings.sync_base_url} />
    </>
  );
}

/** The key goes straight to the system keychain, independently of the settings form, and is synced end-to-end encrypted. */
function ApiKeySettings({ syncBaseUrl }: { syncBaseUrl: string }) {
  const { t } = useI18n();
  const [apiKey, setApiKey] = useState("");
  const [hasKey, setHasKey] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  useEffect(() => {
    void api
      .hasAiApiKey()
      .then(setHasKey)
      .catch((reason) => setError(errorMessage(reason)));
  }, []);

  async function change(action: () => Promise<void>, success: string) {
    setBusy(true);
    setError("");
    setMessage("");
    try {
      await action();
      setMessage(t(success));
      void syncAiConfig(syncBaseUrl).catch(() => undefined);
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  return (
    <SettingsGroup title={t("API-Schlüssel")}>
      <PasswordField
        label={t("API-Schlüssel")}
        description={t(
          "Der Schlüssel liegt im System-Schlüsselbund, niemals in SQLite oder im Frontend-Speicher. Mit Konto wird er Ende-zu-Ende verschlüsselt mit deinen Geräten synchronisiert.",
        )}
        messages={{
          showPassword: t("Schlüssel anzeigen"),
          hidePassword: t("Schlüssel verbergen"),
        }}
        autoComplete="off"
        value={apiKey}
        onChange={(event) => setApiKey(event.target.value)}
        placeholder={hasKey ? "••••••••••••" : "sk-…"}
      />
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
      {message && <Alert tone="success" title={message} />}
      <div className="flex justify-end gap-2">
        {hasKey && (
          <Button
            type="button"
            variant="danger"
            disabled={busy}
            onClick={() =>
              void change(async () => {
                await api.clearAiApiKey();
                setHasKey(false);
              }, "API-Schlüssel entfernt.")
            }
          >
            {t("Schlüssel entfernen")}
          </Button>
        )}
        <Button
          type="button"
          variant="secondary"
          loading={busy}
          disabled={!apiKey.trim()}
          onClick={() =>
            void change(async () => {
              await api.setAiApiKey(apiKey);
              setApiKey("");
              setHasKey(true);
            }, "API-Schlüssel sicher im System-Schlüsselbund gespeichert.")
          }
        >
          {t("Schlüssel speichern")}
        </Button>
      </div>
    </SettingsGroup>
  );
}
