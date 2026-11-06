import { createContext, useContext, useMemo, type ReactNode } from "react";
import { api, notifyDataChanged, syncAiConfig } from "@/lib/tauri";
import type { AuthStatus, ConnectionMode } from "@/lib/types";
import { useData } from "@/hooks/use-data";

interface ConnectionState {
  ready: boolean;
  mode: ConnectionMode | null;
  session: AuthStatus | null;
}

interface Connection extends ConnectionState {
  /** Remembers a successful sign-in and brings in the account's AI settings. */
  completeSignIn: (baseUrl: string) => Promise<void>;
  continueOffline: () => Promise<void>;
  signOut: () => Promise<void>;
  /** Returns an offline user to the welcome screen to sign in or register. */
  chooseAgain: () => Promise<void>;
}

const ConnectionContext = createContext<Connection | null>(null);

/** Knows who is signed in and shows the welcome screen until the user has decided how to use the app. */
export function ConnectionProvider({
  welcome,
  children,
}: {
  welcome: ReactNode;
  children: ReactNode;
}) {
  const { data, error, reload } = useData<ConnectionState>(
    async () => ({
      ready: true,
      mode: await api.connectionMode(),
      session: await api.authStatus(),
    }),
    { ready: false, mode: null, session: null },
  );
  const connection = useMemo<Connection>(
    () => ({
      ...data,
      completeSignIn: async (baseUrl) => {
        await api.setConnectionMode("account");
        await syncAiConfig(baseUrl).catch(() => undefined);
        await reload();
        notifyDataChanged();
      },
      continueOffline: async () => {
        await api.setConnectionMode("offline");
        await reload();
      },
      signOut: async () => {
        const settings = await api.settings();
        await api.logout(settings.sync_base_url);
        await api.setConnectionMode(null);
        await reload();
        notifyDataChanged();
      },
      chooseAgain: async () => {
        await api.setConnectionMode(null);
        await reload();
      },
    }),
    [data, reload],
  );
  const needsWelcome = data.ready && !data.session && data.mode !== "offline";
  return (
    <ConnectionContext.Provider value={connection}>
      {!data.ready && !error ? null : needsWelcome ? welcome : children}
    </ConnectionContext.Provider>
  );
}

export function useConnection() {
  const connection = useContext(ConnectionContext);
  if (!connection) throw new Error("useConnection needs a ConnectionProvider");
  return connection;
}
