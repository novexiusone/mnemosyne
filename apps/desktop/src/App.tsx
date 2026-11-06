import { useEffect } from "react";
import { Navigate, Outlet, Route, Routes } from "react-router-dom";
import { ThemeProvider } from "@/components/theme-provider";
import { DeepLinkListener } from "@/features/notifications/deep-link-listener";
import { SyncProvider } from "@/features/sync/sync-provider";
import { ConnectionProvider } from "@/features/account/connection";
import { WelcomePage } from "@/features/account/welcome-page";
import { I18nProvider } from "@/features/settings/i18n";
import { relayDataChangesFromOtherWindows } from "@/lib/window-events";
import { AppShell } from "@/components/app-shell";
import { OverviewPage } from "@/pages/overview-page";
import { DecksPage } from "@/pages/decks-page";
import { DeckDetailPage } from "@/pages/deck-detail-page";
import { CardEditorPage } from "@/pages/card-editor-page";
import { CardWindowPage } from "@/pages/card-window-page";
import { CreatePage } from "@/pages/create-page";
import { ReviewPage } from "@/pages/review-page";
import { AiPage } from "@/pages/ai-page";
import { SettingsPage } from "@/pages/settings-page";

/** Everything only the main window runs. Other windows must not start a second sync loop or deep-link listener. */
function MainWindow() {
  return (
    <ConnectionProvider welcome={<WelcomePage />}>
      <DeepLinkListener />
      <SyncProvider>
        <Outlet />
      </SyncProvider>
    </ConnectionProvider>
  );
}

export default function App() {
  useEffect(() => relayDataChangesFromOtherWindows(), []);
  return (
    <I18nProvider>
      <ThemeProvider>
        <Routes>
          <Route path="card-window" element={<CardWindowPage />} />
          <Route element={<MainWindow />}>
            <Route element={<AppShell />}>
              <Route index element={<OverviewPage />} />
              <Route path="decks" element={<DecksPage />} />
              <Route path="decks/:deckId" element={<DeckDetailPage />} />
              <Route path="cards/:noteId/edit" element={<CardEditorPage />} />
              <Route path="create" element={<CreatePage />} />
              <Route path="import" element={<Navigate to="/settings#import-export" replace />} />
              <Route path="ai" element={<AiPage />} />
              <Route path="*" element={<OverviewPage />} />
            </Route>
            <Route path="settings" element={<SettingsPage />} />
            <Route path="review" element={<ReviewPage />} />
            <Route path="review/:deckId" element={<ReviewPage />} />
          </Route>
        </Routes>
      </ThemeProvider>
    </I18nProvider>
  );
}
