import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { api, errorMessage, notifyDataChanged, syncAiConfig } from "@/lib/tauri";
import { useConnection } from "@/features/account/connection";

const CHANGE_DELAY_MS = 2000;
const BACKGROUND_INTERVAL_MS = 60_000;

interface SyncState {
  syncing: boolean;
  lastSynced: Date | null;
  error: string;
  synchronize: () => Promise<void>;
}

const SyncContext = createContext<SyncState>({
  syncing: false,
  lastSynced: null,
  error: "",
  synchronize: async () => undefined,
});

/** Keeps a signed-in device in sync: at start, when the window regains focus, shortly after local changes and once a minute for changes from other devices. */
export function SyncProvider({ children }: { children: React.ReactNode }) {
  const { session } = useConnection();
  const [syncing, setSyncing] = useState(false);
  const [lastSynced, setLastSynced] = useState<Date | null>(null);
  const [error, setError] = useState("");
  const applyingRemote = useRef(false);
  const signedIn = Boolean(session);

  const synchronize = useCallback(async () => {
    setSyncing(true);
    try {
      const settings = await api.settings();
      await syncAiConfig(settings.sync_base_url);
      const status = await api.syncLibrary(settings.sync_base_url);
      if (status.state === "synced") {
        setLastSynced(new Date());
        setError("");
        if (status.pulled > 0) {
          // The reload this causes must not count as a new local change.
          applyingRemote.current = true;
          notifyDataChanged();
          applyingRemote.current = false;
        }
      }
    } catch (reason) {
      setError(errorMessage(reason));
    } finally {
      setSyncing(false);
    }
  }, []);

  useEffect(() => {
    if (!signedIn) return;
    let timer: number | undefined;
    const soon = () => {
      if (applyingRemote.current) return;
      window.clearTimeout(timer);
      timer = window.setTimeout(() => void synchronize(), CHANGE_DELAY_MS);
    };
    const now = () => void synchronize();
    void Promise.resolve().then(now);
    const interval = window.setInterval(now, BACKGROUND_INTERVAL_MS);
    window.addEventListener("focus", now);
    window.addEventListener("mnemosyne:data-changed", soon);
    return () => {
      window.clearTimeout(timer);
      window.clearInterval(interval);
      window.removeEventListener("focus", now);
      window.removeEventListener("mnemosyne:data-changed", soon);
    };
  }, [signedIn, synchronize]);

  const value = useMemo(
    () => ({ syncing, lastSynced, error, synchronize }),
    [syncing, lastSynced, error, synchronize],
  );
  return <SyncContext.Provider value={value}>{children}</SyncContext.Provider>;
}

export function useSync() {
  return useContext(SyncContext);
}
