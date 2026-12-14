import { useEffect, useState } from "react";
import { Copy, RefreshCw } from "lucide-react";
import { api, errorMessage } from "@/lib/tauri";
import type { McpConfig } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { SettingsGroup } from "@/features/settings/settings-group";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import { Checkbox } from "@/components/arc/checkbox/checkbox";
import { NumberField } from "@/components/arc/number-field/number-field";
import { PasswordField } from "@/components/arc/password-field/password-field";

function connectCommand(config: McpConfig, token: string) {
  return `claude mcp add --transport http mnemosyne http://127.0.0.1:${config.port}/mcp --header "Authorization: Bearer ${token}"`;
}

/** Every change here applies at once: the server starts, stops or restarts, so there is no save button. */
export function McpSettings() {
  const { language, t } = useI18n();
  const [config, setConfig] = useState<McpConfig | null>(null);
  const [token, setToken] = useState("");
  const [busy, setBusy] = useState(false);
  const [copied, setCopied] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    void Promise.all([api.mcpConfig(), api.mcpToken()])
      .then(([loadedConfig, loadedToken]) => {
        setConfig(loadedConfig);
        setToken(loadedToken);
      })
      .catch((reason) => setError(errorMessage(reason)));
  }, []);

  async function apply(patch: Partial<McpConfig>) {
    if (!config) return;
    setBusy(true);
    setError("");
    try {
      setConfig(await api.setMcpConfig({ ...config, ...patch }));
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  async function regenerate() {
    setBusy(true);
    setError("");
    try {
      setToken(await api.regenerateMcpToken());
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  async function copyCommand() {
    if (!config) return;
    await navigator.clipboard.writeText(connectCommand(config, token));
    setCopied(true);
    window.setTimeout(() => setCopied(false), 2000);
  }

  return (
    <SettingsGroup
      title={t("MCP-Server")}
      description={t(
        "Lässt einen MCP-Client wie Claude Decks, Ordner und Notizen verwalten, solange Mnemosyne läuft. Der Server lauscht nur auf diesem Computer.",
      )}
    >
      {config && (
        <div className="flex flex-col gap-5">
          <Checkbox
            label={t("MCP-Server aktivieren")}
            description={t("Ohne Zugriffstoken lehnt der Server jede Anfrage ab.")}
            checked={config.enabled}
            disabled={busy}
            onCheckedChange={(checked) => void apply({ enabled: checked === true })}
          />
          <NumberField
            stepLabels={{ increase: t("{label} erhöhen"), decrease: t("{label} verringern") }}
            label={t("Port")}
            value={config.port}
            onValueChange={(port) => void apply({ port })}
            min={1024}
            max={65535}
            locale={language === "de" ? "de-DE" : "en-US"}
            disabled={busy}
          />
          <Checkbox
            label={t("Löschen erlauben")}
            description={t(
              "Bietet Werkzeuge an, die Notizen, Decks und Ordner löschen. Gelöschte Decks nehmen ihre Karten mit.",
            )}
            checked={config.allow_delete}
            disabled={busy}
            onCheckedChange={(checked) => void apply({ allow_delete: checked === true })}
          />
          <PasswordField
            label={t("Zugriffstoken")}
            value={token}
            readOnly
            messages={{
              showPassword: t("Zugriffstoken anzeigen"),
              hidePassword: t("Zugriffstoken verbergen"),
            }}
          />
          <div className="flex flex-wrap items-center gap-3">
            <Button variant="secondary" onClick={() => void copyCommand()}>
              <Copy size={16} />
              {copied ? t("Kopiert") : t("Befehl kopieren")}
            </Button>
            <Button variant="secondary" loading={busy} onClick={() => void regenerate()}>
              <RefreshCw size={16} />
              {t("Token erneuern")}
            </Button>
            <span className="text-[13px] text-muted-foreground">
              {t("Bisherige Clients verlieren den Zugriff.")}
            </span>
          </div>
        </div>
      )}
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
    </SettingsGroup>
  );
}
