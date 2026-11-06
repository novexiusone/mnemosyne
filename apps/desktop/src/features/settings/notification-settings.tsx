import { useState } from "react";
import { isPermissionGranted, requestPermission } from "@tauri-apps/plugin-notification";
import { BellRing, Clock3 } from "lucide-react";
import { api, errorMessage } from "@/lib/tauri";
import type { Settings } from "@/lib/types";
import { useI18n } from "@/features/settings/i18n";
import { SettingsGroup } from "@/features/settings/settings-group";
import { Button } from "@/components/arc/button/button";
import { Checkbox } from "@/components/arc/checkbox/checkbox";
import { NumberField } from "@/components/arc/number-field/number-field";
import { Alert } from "@/components/arc/alert/alert";

export function NotificationSettings({
  settings,
  onChange,
}: {
  settings: Settings;
  onChange: (patch: Partial<Settings>) => void;
}) {
  const { language, t } = useI18n();
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const locale = language === "de" ? "de-DE" : "en-US";

  async function toggleEnabled(enabled: boolean) {
    setError("");
    if (!enabled) {
      onChange({ notifications_enabled: false });
      return;
    }
    setBusy(true);
    try {
      const granted = (await isPermissionGranted()) || (await requestPermission()) === "granted";
      if (granted) onChange({ notifications_enabled: true });
      else setError(t("Benachrichtigungen wurden in den macOS-Einstellungen nicht erlaubt."));
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  async function sendTest() {
    setBusy(true);
    setError("");
    setMessage("");
    try {
      await api.sendTestNotification();
      setMessage(t("Die Testbenachrichtigung erscheint in 5 Sekunden."));
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setBusy(false);
    }
  }

  return (
    <SettingsGroup
      title={t("Erinnerungen")}
      description={t(
        "Lokale Digest-Benachrichtigungen, wenn Karten innerhalb der nächsten 24 Stunden fällig werden.",
      )}
    >
      <div className="flex flex-col gap-5">
        <Checkbox
          label={t("Beim Lernen erinnern")}
          description={t(
            "Eine Benachrichtigung pro Tag und Inhalt, auch wenn Mnemosyne geschlossen ist.",
          )}
          checked={settings.notifications_enabled}
          onCheckedChange={(checked) => void toggleEnabled(checked === true)}
          disabled={busy}
        />
        <div className="grid gap-5 sm:grid-cols-2">
          <NumberField
            stepLabels={{ increase: t("{label} erhöhen"), decrease: t("{label} verringern") }}
            label={t("Stunde")}
            value={settings.notification_hour}
            onValueChange={(value) => onChange({ notification_hour: value })}
            min={0}
            max={23}
            locale={locale}
          />
          <NumberField
            stepLabels={{ increase: t("{label} erhöhen"), decrease: t("{label} verringern") }}
            label={t("Minute")}
            value={settings.notification_minute}
            onValueChange={(value) => onChange({ notification_minute: value })}
            min={0}
            max={59}
            locale={locale}
          />
        </div>
        <Checkbox
          label={t("Am Wochenende pausieren")}
          description={t("Erinnerungen werden auf den nächsten Werktag verschoben.")}
          checked={settings.notification_skip_weekends}
          onCheckedChange={(checked) => onChange({ notification_skip_weekends: checked === true })}
        />
        <div className="flex items-center gap-3">
          <Button variant="secondary" loading={busy} onClick={() => void sendTest()}>
            <BellRing size={16} />
            {t("Testbenachrichtigung")}
          </Button>
          <span className="inline-flex items-center gap-2 text-[13px] text-muted-foreground">
            <Clock3 size={15} />
            {t("Klick öffnet direkt die Wiederholung")}
          </span>
        </div>
        {message && <Alert tone="success" title={message} />}
        {error && (
          <Alert tone="danger" title={t("Fehler")}>
            {t(error)}
          </Alert>
        )}
      </div>
    </SettingsGroup>
  );
}
