import { useState } from "react";
import { errorMessage } from "@/lib/tauri";
import type { Settings } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { useConnection } from "@/features/account/connection";
import { SettingsGroup } from "@/features/settings/settings-group";
import { Button } from "@/components/arc/button/button";
import { Input } from "@/components/arc/input/input";
import { Alert } from "@/components/arc/alert/alert";

/** Signing in and registering happen on the welcome screen; this shows the result. */
export function AccountSettings({
  settings,
  onChange,
}: {
  settings: Settings;
  onChange: (patch: Partial<Settings>) => void;
}) {
  const { t } = useI18n();
  const { session, signOut, chooseAgain } = useConnection();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function leave() {
    setBusy(true);
    setError("");
    try {
      await (session ? signOut() : chooseAgain());
    } catch (reason) {
      setError(errorMessage(reason));
      setBusy(false);
    }
  }

  return (
    <SettingsGroup
      title={t("Konto")}
      description={t(
        "Konto für die Mnemosyne Sync API. Dein Passwort verschlüsselt deine synchronisierten Daten und verlässt dieses Gerät nie. Geht es verloren, sind die Daten nur noch über ein angemeldetes Gerät zu retten.",
      )}
    >
      <Input
        label={t("API-URL")}
        type="url"
        value={settings.sync_base_url}
        onChange={(event) => onChange({ sync_base_url: event.target.value })}
        required
      />
      {session ? (
        <div className="text-[13px]">
          <p className="font-medium">{session.email}</p>
          <p className="text-muted-foreground">
            {session.device_name} ·{" "}
            {session.email_verified ? t("E-Mail verifiziert") : t("E-Mail nicht verifiziert")}
          </p>
        </div>
      ) : (
        <p className="text-[13px] text-muted">{t("Du nutzt Mnemosyne offline.")}</p>
      )}
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
      <div className="flex justify-end">
        <Button type="button" variant="secondary" loading={busy} onClick={() => void leave()}>
          {t(session ? "Abmelden" : "Anmelden oder registrieren")}
        </Button>
      </div>
    </SettingsGroup>
  );
}
