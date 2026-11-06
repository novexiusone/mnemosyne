import { useState, type ReactNode } from "react";
import { ArrowLeft } from "lucide-react";
import { api, errorMessage } from "@/lib/tauri";
import type { Settings } from "@/lib/types";
import { useData } from "@/hooks/use-data";
import { useTheme } from "@/components/theme-provider";
import { useI18n } from "@/features/settings/i18n";
import { useConnection } from "@/features/account/connection";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import { Input } from "@/components/arc/input/input";
import darkIcon from "@/../assets/mnemosyne-dark.svg";
import lightIcon from "@/../assets/mnemosyne-light.svg";

const DEVICE_NAME = "Mnemosyne Desktop";

type Step = "choose" | "login" | "register";

/** The first screen: sign in, register or use the app offline. */
export function WelcomePage() {
  const { t } = useI18n();
  const { theme } = useTheme();
  const { continueOffline } = useConnection();
  const [step, setStep] = useState<Step>("choose");
  const [notice, setNotice] = useState("");
  return (
    <div className="flex min-h-screen items-center justify-center bg-page px-4 py-10">
      <main className="flex w-full max-w-[420px] flex-col gap-6">
        <header className="flex flex-col items-center gap-3 text-center">
          <img
            src={theme === "dark" ? darkIcon : lightIcon}
            alt=""
            className="size-14 rounded-panel"
          />
          <h1 className="text-2xl font-semibold">{t("Willkommen bei Mnemosyne")}</h1>
          <p className="text-muted">
            {t(
              step === "register"
                ? "Erstelle ein Konto, um deine Karten verschlüsselt zu synchronisieren."
                : "Melde dich an, um deine Karten mit deinen anderen Geräten zu synchronisieren.",
            )}
          </p>
        </header>
        <Panel>
          {step === "choose" ? (
            <div className="flex flex-col gap-2">
              <Button size="lg" onClick={() => setStep("login")}>
                {t("Anmelden")}
              </Button>
              <Button size="lg" variant="secondary" onClick={() => setStep("register")}>
                {t("Konto erstellen")}
              </Button>
              <Button size="lg" variant="ghost" onClick={() => void continueOffline()}>
                {t("Offline nutzen")}
              </Button>
              <p className="pt-2 text-center text-xs text-muted">
                {t("Ohne Konto bleiben deine Karten nur auf diesem Gerät.")}
              </p>
            </div>
          ) : (
            <AccountForm
              key={step}
              mode={step}
              notice={notice}
              onBack={() => {
                setNotice("");
                setStep("choose");
              }}
              onVerificationRequired={() => {
                setNotice(
                  t("Bitte bestätige deine E-Mail-Adresse und melde dich anschließend an."),
                );
                setStep("login");
              }}
            />
          )}
        </Panel>
      </main>
    </div>
  );
}

function Panel({ children }: { children: ReactNode }) {
  return (
    <section className="rounded-panel border bg-surface p-7 shadow-[var(--shadow-raised)]">
      {children}
    </section>
  );
}

function AccountForm({
  mode,
  notice,
  onBack,
  onVerificationRequired,
}: {
  mode: "login" | "register";
  notice: string;
  onBack: () => void;
  onVerificationRequired: () => void;
}) {
  const { t } = useI18n();
  const { completeSignIn } = useConnection();
  const { data: saved } = useData<Settings | null>(api.settings, null);
  const [server, setServer] = useState<string | null>(null);
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [repeated, setRepeated] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const registering = mode === "register";
  const baseUrl = server ?? saved?.sync_base_url ?? "";

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    if (registering && password !== repeated) {
      setError(t("Die Passwörter stimmen nicht überein."));
      return;
    }
    setBusy(true);
    setError("");
    try {
      if (saved && baseUrl !== saved.sync_base_url) {
        await api.updateSettings({ ...saved, sync_base_url: baseUrl.trim() });
      }
      const url = baseUrl.trim();
      const session = registering
        ? await api.register(url, email, password, DEVICE_NAME)
        : await api.login(url, email, password, DEVICE_NAME);
      if (session) await completeSignIn(url);
      else onVerificationRequired();
    } catch (reason) {
      setError(errorMessage(reason));
      setBusy(false);
    }
  }

  return (
    <form onSubmit={submit} className="flex flex-col gap-4">
      <button
        type="button"
        onClick={onBack}
        className="flex w-fit items-center gap-1.5 text-[13px] text-muted transition-colors hover:text-foreground"
      >
        <ArrowLeft size={16} strokeWidth={1.5} aria-hidden="true" />
        {t("Zurück")}
      </button>
      <h2 className="text-xl font-semibold">{t(registering ? "Konto erstellen" : "Anmelden")}</h2>
      <Input
        label={t("Server")}
        type="url"
        value={baseUrl}
        onChange={(event) => setServer(event.target.value)}
        placeholder="https://sync.example.com"
        required
      />
      <Input
        label={t("E-Mail")}
        type="email"
        value={email}
        onChange={(event) => setEmail(event.target.value)}
        autoComplete="email"
        required
      />
      <Input
        label={t("Passwort")}
        description={
          registering
            ? t(
                "Mindestens 12 Zeichen. Dein Passwort verschlüsselt deine Daten: Geht es verloren, lassen sie sich nur über ein angemeldetes Gerät retten.",
              )
            : undefined
        }
        type="password"
        value={password}
        onChange={(event) => setPassword(event.target.value)}
        autoComplete={registering ? "new-password" : "current-password"}
        minLength={12}
        maxLength={128}
        required
      />
      {registering && (
        <Input
          label={t("Passwort wiederholen")}
          type="password"
          value={repeated}
          onChange={(event) => setRepeated(event.target.value)}
          autoComplete="new-password"
          required
        />
      )}
      {notice && (
        <Alert tone="success" title={t("Registrierung abgeschlossen")}>
          {notice}
        </Alert>
      )}
      {error && (
        <Alert tone="danger" title={t("Fehler")}>
          {t(error)}
        </Alert>
      )}
      <Button type="submit" size="lg" loading={busy}>
        {t(registering ? "Konto erstellen" : "Anmelden")}
      </Button>
    </form>
  );
}
