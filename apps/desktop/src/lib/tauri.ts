import { invoke } from "@tauri-apps/api/core";
import { broadcastDataChanged, dispatchDataChanged } from "./window-events";
import type {
  AiDraft,
  CardView,
  Dashboard,
  Deck,
  DeckFolder,
  DeckFolderInput,
  DeckInput,
  Generation,
  GenerationRequest,
  ImportedMedia,
  ImportSummary,
  NoteInput,
  NoteView,
  SchedulingState,
  ScoreInputs,
  McpConfig,
  Settings,
} from "./types";

export const api = {
  listDecks: () => invoke<Deck[]>("list_decks"),
  createDeck: (input: DeckInput) => invoke<Deck>("create_deck", { input }),
  updateDeck: (id: string, input: DeckInput) => invoke<Deck>("update_deck", { id, input }),
  deleteDeck: (id: string) => invoke<void>("delete_deck", { id }),
  reorderDecks: (folderId: string | null, ids: string[]) =>
    invoke<void>("reorder_decks", { folderId, ids }),
  listFolders: () => invoke<DeckFolder[]>("list_folders"),
  createFolder: (input: DeckFolderInput) => invoke<DeckFolder>("create_folder", { input }),
  updateFolder: (id: string, input: DeckFolderInput) =>
    invoke<DeckFolder>("update_folder", { id, input }),
  deleteFolder: (id: string) => invoke<void>("delete_folder", { id }),
  reorderFolders: (ids: string[]) => invoke<void>("reorder_folders", { ids }),
  moveFolder: (id: string, parentId: string | null) =>
    invoke<DeckFolder>("move_folder", { id, parentId }),
  listNotes: (deckId?: string, query?: string) =>
    invoke<NoteView[]>("list_notes", { deckId: deckId ?? null, query: query ?? null }),
  createNote: (input: NoteInput) => invoke<NoteView>("create_note", { input }),
  createNotes: (inputs: NoteInput[]) => invoke<number>("create_notes", { inputs }),
  createDeckWithNotes: (deck: DeckInput, notes: NoteInput[]) =>
    invoke<Deck>("create_deck_with_notes", { deck, notes }),
  updateNote: (id: string, input: NoteInput) => invoke<NoteView>("update_note", { id, input }),
  deleteNote: (id: string) => invoke<void>("delete_note", { id }),
  reviewQueue: (deckId?: string) =>
    invoke<CardView[]>("get_review_queue", { deckId: deckId ?? null }),
  recordReview: (
    cardId: string,
    rating: number,
    reviewDurationMs: number,
    previous: SchedulingState,
    next: SchedulingState,
    reviewedAt: number,
  ) =>
    invoke<CardView>("record_review", {
      cardId,
      rating,
      reviewDurationMs,
      previous,
      next,
      reviewedAt,
    }),
  dashboard: () => invoke<Dashboard>("get_dashboard"),
  scoreInputs: () => invoke<ScoreInputs>("get_score_inputs"),
  recordScore: (value: number) => invoke<number | null>("record_score", { value }),
  settings: () => invoke<Settings>("get_settings"),
  updateSettings: (settings: Settings) => invoke<Settings>("update_settings", { settings }),
  mcpConfig: () => invoke<McpConfig>("get_mcp_config"),
  setMcpConfig: (config: McpConfig) => invoke<McpConfig>("set_mcp_config", { config }),
  mcpToken: () => invoke<string>("get_mcp_token"),
  regenerateMcpToken: () => invoke<string>("regenerate_mcp_token"),
  exportCsv: (path: string, deckId?: string) =>
    invoke<number>("export_csv", { path, deckId: deckId ?? null }),
  inspectApkg: (path: string) => invoke<ImportSummary>("inspect_apkg", { path }),
  importApkg: (path: string, targetDeckId?: string) =>
    invoke<ImportSummary>("import_apkg", { path, targetDeckId: targetDeckId ?? null }),
  generateCards: (request: GenerationRequest) => invoke<Generation>("generate_cards", { request }),
  rewriteCard: (text: string, draft: AiDraft) => invoke<AiDraft>("rewrite_card", { text, draft }),
  setAiApiKey: (apiKey: string) => invoke<void>("set_ai_api_key", { apiKey }),
  hasAiApiKey: () => invoke<boolean>("has_ai_api_key"),
  clearAiApiKey: () => invoke<void>("clear_ai_api_key"),
  connectionMode: () => invoke<import("./types").ConnectionMode | null>("get_connection_mode"),
  setConnectionMode: (mode: import("./types").ConnectionMode | null) =>
    invoke<void>("set_connection_mode", { mode }),
  mediaDir: () => invoke<string>("get_media_dir"),
  importMedia: (sourcePath: string) => invoke<ImportedMedia>("import_media", { sourcePath }),
  importMediaBytes: (bytes: number[], extension: string) =>
    invoke<ImportedMedia>("import_media_bytes", { bytes, extension }),
  syncNotifications: () => invoke<void>("sync_notifications"),
  sendTestNotification: () => invoke<void>("send_test_notification"),
  login: (baseUrl: string, email: string, password: string, deviceName: string) =>
    invoke<import("./types").AuthStatus>("login", { baseUrl, email, password, deviceName }),
  register: (baseUrl: string, email: string, password: string, deviceName: string) =>
    invoke<import("./types").AuthStatus | null>("register", {
      baseUrl,
      email,
      password,
      deviceName,
    }),
  refreshSession: (baseUrl: string) =>
    invoke<import("./types").AuthStatus | null>("refresh_session", { baseUrl }),
  authStatus: () => invoke<import("./types").AuthStatus | null>("auth_status"),
  logout: (baseUrl: string) => invoke<void>("logout", { baseUrl }),
  syncLibrary: (baseUrl: string) =>
    invoke<import("./types").LibrarySyncStatus>("sync_library", { baseUrl }),
  syncAiConfig: (baseUrl: string) =>
    invoke<import("./types").AiSyncStatus>("sync_ai_config", { baseUrl }),
};

export function errorMessage(error: unknown): string {
  return typeof error === "string" ? error : error instanceof Error ? error.message : String(error);
}

/** Pushes and pulls the encrypted AI configuration; reloads the data when another device's configuration was taken over. */
export async function syncAiConfig(baseUrl: string) {
  const status = await api.syncAiConfig(baseUrl);
  if (status.state === "synced" && status.applied) notifyDataChanged();
  return status;
}

export function notifyDataChanged() {
  dispatchDataChanged();
  broadcastDataChanged();
  void api.syncNotifications().catch(() => undefined);
}
