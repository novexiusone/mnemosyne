export type CardKind = "basic" | "cloze" | "reversed" | "typein" | "image_occlusion";

export interface Occlusion {
  id: string;
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface Deck {
  id: string;
  name: string;
  description: string;
  favorite: boolean;
  new_cards_per_day: number;
  created_at: number;
  updated_at: number;
  new_count: number;
  learning_count: number;
  due_count: number;
  total_count: number;
  folder_id: string | null;
  icon: string;
  position: number;
}

export interface DeckFolder {
  id: string;
  name: string;
  icon: string;
  parent_id: string | null;
  position: number;
  created_at: number;
  updated_at: number;
}

export interface DeckFolderInput {
  name: string;
  icon?: string;
  parent_id?: string | null;
}

export interface DeckInput {
  name: string;
  description?: string;
  favorite?: boolean;
  new_cards_per_day?: number;
  folder_id?: string | null;
  icon?: string;
}

export interface NoteInput {
  deck_id: string;
  kind: CardKind;
  front: string;
  back: string;
  tags: string;
  case_sensitive?: boolean;
  ignore_whitespace?: boolean;
  occlusions?: Occlusion[];
  hint?: string;
}

export interface NoteView extends NoteInput {
  id: string;
  deck_name: string;
  created_at: number;
  updated_at: number;
  card_count: number;
  due_count: number;
}

export interface SchedulingState {
  due: number;
  stability: number;
  stability_fast: number;
  difficulty: number;
  elapsed_days: number;
  scheduled_days: number;
  learning_steps: number;
  reps: number;
  lapses: number;
  state: number;
  last_review: number | null;
}

export interface CardView extends SchedulingState {
  id: string;
  note_id: string;
  deck_id: string;
  deck_name: string;
  kind: CardKind;
  front: string;
  back: string;
  tags: string;
  case_sensitive?: boolean;
  ignore_whitespace?: boolean;
  occlusions?: Occlusion[];
  hint?: string;
  cloze_index: number;
}

export interface ActivityDay {
  date: string;
  count: number;
}

export interface ScoreCard {
  due: number;
  stability: number;
  stability_fast: number;
  difficulty: number;
  last_review: number | null;
}

export interface ScoreInputs {
  cards: ScoreCard[];
  active_days: number;
  window_days: number;
}

export interface Dashboard {
  due_today: number;
  streak: number;
  retention: number;
  total_reviews: number;
  active_days: number;
  activity: ActivityDay[];
}

export type McpPermission =
  `${"read" | "create" | "update" | "delete"}_${"decks" | "folders" | "cards"}` | "read_statistics";

export interface McpConfig {
  enabled: boolean;
  port: number;
  permissions: McpPermission[];
}

export interface Settings {
  new_cards_per_day: number;
  desired_retention: number;
  theme: string;
  language: string;
  ai_base_url: string;
  ai_model: string;
  ai_prompt: string;
  sync_base_url: string;
  notifications_enabled: boolean;
  notification_hour: number;
  notification_minute: number;
  notification_skip_weekends: boolean;
}

export interface ImportSummary {
  decks: number;
  notes: number;
  cards: number;
  media: number;
  warnings: string[];
}

export interface AuthStatus {
  email: string;
  device_name: string;
  email_verified: boolean;
  access_token_expires_at: number;
}

export type ConnectionMode = "account" | "offline";

export type AiSyncStatus = { state: "signed_out" } | { state: "synced"; applied: boolean };

export type AiCardKind = "basic" | "reversed" | "cloze" | "typein";

export interface AiDraft {
  kind: AiCardKind;
  front: string;
  back: string;
  hint: string;
  tags: string;
}

export interface GenerationRequest {
  text: string;
  kinds: AiCardKind[];
  count: number | null;
  focus: string;
  with_hints: boolean;
  avoid: string[];
}

export interface Generation {
  deck_name: string;
  cards: AiDraft[];
}

export interface ImportedMedia {
  filename: string;
  original_bytes: number;
  stored_bytes: number;
}

export type LibrarySyncStatus =
  { state: "signed_out" } | { state: "busy" } | { state: "synced"; pulled: number; pushed: number };
