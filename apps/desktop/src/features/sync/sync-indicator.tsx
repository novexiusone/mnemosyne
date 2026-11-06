import { useI18n } from "@/features/settings/i18n";
import { useSync } from "@/features/sync/sync-provider";
import { cn } from "@/lib/utils";

/** Literal traffic-light colors: the theme's success and warning tokens are teal and brown. */
const dotClass = {
  failed: "bg-danger",
  syncing: "bg-warning motion-safe:animate-pulse",
  synced: "bg-success",
};

/** Shows whether this device is in sync; until the first run finishes it counts as still syncing. */
export function SyncIndicator() {
  const { t, language } = useI18n();
  const { syncing, lastSynced, error } = useSync();
  const state = syncing ? "syncing" : error ? "failed" : lastSynced ? "synced" : "syncing";
  const time = lastSynced?.toLocaleTimeString(language === "de" ? "de-DE" : "en-US", {
    hour: "2-digit",
    minute: "2-digit",
  });
  const label = {
    failed: t("Synchronisierung fehlgeschlagen"),
    syncing: t("Wird synchronisiert …"),
    synced: t("Synchronisiert um {time}", { time: time ?? "" }),
  }[state];

  return (
    <p role="status" className="flex items-center gap-2.5 px-2.5 py-1.5 text-xs text-muted">
      <span className="flex size-4 flex-none items-center justify-center" aria-hidden="true">
        <span className={cn("size-2.5 rounded-full", dotClass[state])} />
      </span>
      <span className="min-w-0 flex-1">{label}</span>
    </p>
  );
}
