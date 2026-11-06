import { useState } from "react";
import { useNavigate } from "react-router-dom";
import {
  Check,
  ChevronRight,
  ChevronsUpDown,
  Globe,
  LogIn,
  LogOut,
  Moon,
  RefreshCw,
  Settings,
  Sun,
  type LucideIcon,
} from "lucide-react";
import { errorMessage } from "@/lib/tauri";
import { useTheme } from "@/components/theme-provider";
import { useI18n, type Language } from "@/features/settings/i18n";
import { useConnection } from "@/features/account/connection";
import { SyncIndicator } from "@/features/sync/sync-indicator";
import { useSync } from "@/features/sync/sync-provider";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/arc/popover/popover";
import { cn } from "@/lib/utils";

const languages: { value: Language; label: string }[] = [
  { value: "de", label: "Deutsch" },
  { value: "en", label: "Englisch" },
];

const rowClass =
  "flex h-9 w-full items-center gap-2.5 rounded-control px-2.5 text-[13px] transition-colors hover:bg-surface-hover";

/** There is no profile name on the account, so the email's first part stands in for it. */
function displayName(email: string) {
  const name = email.split("@")[0] ?? "";
  return name.charAt(0).toUpperCase() + name.slice(1);
}

/** The sidebar's account button with the streak; opens settings, language, theme and sign-out. */
export function AccountMenu({ streak }: { streak: number }) {
  const { t } = useI18n();
  const navigate = useNavigate();
  const { session, signOut, chooseAgain } = useConnection();
  const [open, setOpen] = useState(false);
  const [error, setError] = useState("");
  const name = session ? displayName(session.email) : t("Offline");
  const days = t(streak === 1 ? "{count} Tag" : "{count} Tage", { count: streak });

  async function leave() {
    setError("");
    try {
      await (session ? signOut() : chooseAgain());
      setOpen(false);
    } catch (reason) {
      setError(errorMessage(reason));
    }
  }

  return (
    <div className="mt-auto">
      <Popover open={open} onOpenChange={setOpen}>
        <PopoverTrigger
          aria-label={t("Kontomenü")}
          className="flex w-full items-center gap-2.5 rounded-control border bg-surface p-2 text-left transition-colors hover:bg-surface-hover"
        >
          <span className="flex size-8 shrink-0 items-center justify-center rounded-full bg-accent-subtle text-[13px] font-semibold text-accent">
            {name.charAt(0).toUpperCase()}
          </span>
          <span className="flex min-w-0 flex-1 flex-col">
            <span className="truncate text-[13px] font-medium">{name}</span>
            <span className="truncate text-xs text-muted">
              {t("Serie")}: {days}
            </span>
          </span>
          <ChevronsUpDown size={16} strokeWidth={1.5} aria-hidden="true" className="text-muted" />
        </PopoverTrigger>
        <PopoverContent
          side="top"
          sideOffset={8}
          className="w-[var(--radix-popover-trigger-width)] !p-1.5"
        >
          <p className="truncate px-2.5 py-2 text-[13px] text-muted">
            {session?.email ?? t("Nicht angemeldet")}
          </p>
          <hr className="my-1 border-border" />
          {session && <SyncRow />}
          <MenuRow
            icon={Settings}
            label={t("Einstellungen")}
            onClick={() => {
              setOpen(false);
              navigate("/settings");
            }}
          />
          <LanguageRow />
          <ThemeRow />
          <hr className="my-1 border-border" />
          {error && (
            <p role="alert" className="px-2.5 py-1 text-xs text-danger">
              {t(error)}
            </p>
          )}
          <MenuRow
            icon={session ? LogOut : LogIn}
            label={t(session ? "Abmelden" : "Anmelden")}
            onClick={() => void leave()}
          />
        </PopoverContent>
      </Popover>
    </div>
  );
}

function MenuRow({
  icon: Icon,
  label,
  onClick,
}: {
  icon: LucideIcon;
  label: string;
  onClick: () => void;
}) {
  return (
    <button type="button" onClick={onClick} className={rowClass}>
      <Icon size={16} strokeWidth={1.5} aria-hidden="true" className="text-muted" />
      {label}
    </button>
  );
}

function SyncRow() {
  const { t } = useI18n();
  const { syncing, error, synchronize } = useSync();
  return (
    <>
      <SyncIndicator />
      <button
        type="button"
        disabled={syncing}
        onClick={() => void synchronize()}
        className={cn(rowClass, "disabled:opacity-60")}
      >
        <RefreshCw size={16} strokeWidth={1.5} aria-hidden="true" className="text-muted" />
        <span className="flex-1 text-left">{t("Jetzt synchronisieren")}</span>
      </button>
      {error && (
        <p role="alert" className="px-2.5 py-1 text-xs text-danger">
          {t(error)} {t("Deine Änderungen bleiben gespeichert und werden später synchronisiert.")}
        </p>
      )}
    </>
  );
}

function LanguageRow() {
  const { language, setLanguage, t } = useI18n();
  const [open, setOpen] = useState(false);
  const current = languages.find((item) => item.value === language);
  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger className={rowClass}>
        <Globe size={16} strokeWidth={1.5} aria-hidden="true" className="text-muted" />
        <span className="flex-1 text-left">{t("Sprache")}</span>
        <span className="text-xs text-muted">{current && t(current.label)}</span>
        <ChevronRight size={14} strokeWidth={1.5} aria-hidden="true" className="text-muted" />
      </PopoverTrigger>
      <PopoverContent side="right" sideOffset={10} className="!min-w-36 !p-1.5">
        {languages.map((item) => (
          <button
            key={item.value}
            type="button"
            onClick={() => {
              setLanguage(item.value);
              setOpen(false);
            }}
            className={rowClass}
          >
            <span className="flex-1 text-left">{t(item.label)}</span>
            {item.value === language && (
              <Check size={14} strokeWidth={2} aria-hidden="true" className="text-accent" />
            )}
          </button>
        ))}
      </PopoverContent>
    </Popover>
  );
}

function ThemeRow() {
  const { theme, setTheme } = useTheme();
  const { t } = useI18n();
  const Icon = theme === "dark" ? Moon : Sun;
  const options = [
    { value: "light", icon: Sun, label: t("Hell") },
    { value: "dark", icon: Moon, label: t("Dunkel") },
  ] as const;
  return (
    <div className="flex h-10 items-center gap-2.5 px-2.5 text-[13px]">
      <Icon size={16} strokeWidth={1.5} aria-hidden="true" className="text-muted" />
      <span className="flex-1">{t("Design")}</span>
      <div role="radiogroup" aria-label={t("Design")} className="flex gap-0.5">
        {options.map((option) => (
          <button
            key={option.value}
            type="button"
            role="radio"
            aria-checked={theme === option.value}
            aria-label={option.label}
            onClick={() => setTheme(option.value)}
            className={cn(
              "flex size-7 items-center justify-center rounded-tab transition-colors",
              theme === option.value
                ? "bg-surface-hover text-foreground"
                : "text-secondary hover:text-foreground",
            )}
          >
            <option.icon size={14} strokeWidth={1.75} aria-hidden="true" />
          </button>
        ))}
      </div>
    </div>
  );
}
