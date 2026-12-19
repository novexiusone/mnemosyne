use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct DeckInput {
    pub name: String,
    pub description: Option<String>,
    pub favorite: Option<bool>,
    pub new_cards_per_day: Option<i64>,
    pub folder_id: Option<String>,
    pub icon: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Deck {
    pub id: String,
    pub name: String,
    pub description: String,
    pub favorite: bool,
    pub new_cards_per_day: i64,
    pub created_at: i64,
    pub updated_at: i64,
    pub new_count: i64,
    pub learning_count: i64,
    pub due_count: i64,
    pub total_count: i64,
    pub folder_id: Option<String>,
    pub icon: String,
    pub position: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DeckFolder {
    pub id: String,
    pub name: String,
    pub icon: String,
    pub parent_id: Option<String>,
    pub position: i64,
    pub created_at: i64,
    pub updated_at: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct DeckFolderInput {
    pub name: String,
    pub icon: Option<String>,
    /// Where a new folder goes; moving an existing one has its own command.
    #[serde(default)]
    pub parent_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct NoteInput {
    pub deck_id: String,
    pub kind: String,
    pub front: String,
    pub back: String,
    pub tags: String,
    #[serde(default)]
    pub case_sensitive: Option<bool>,
    #[serde(default)]
    pub ignore_whitespace: Option<bool>,
    #[serde(default)]
    pub occlusions: Option<Vec<Occlusion>>,
    #[serde(default)]
    pub hint: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct Occlusion {
    pub id: String,
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NoteView {
    pub id: String,
    pub deck_id: String,
    pub deck_name: String,
    pub kind: String,
    pub front: String,
    pub back: String,
    pub tags: String,
    pub created_at: i64,
    pub updated_at: i64,
    pub card_count: i64,
    pub due_count: i64,
    #[serde(default)]
    pub case_sensitive: Option<bool>,
    #[serde(default)]
    pub ignore_whitespace: Option<bool>,
    #[serde(default)]
    pub occlusions: Option<Vec<Occlusion>>,
    #[serde(default)]
    pub hint: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SchedulingState {
    pub due: i64,
    pub stability: f64,
    pub stability_fast: f64,
    pub difficulty: f64,
    pub elapsed_days: f64,
    pub scheduled_days: f64,
    pub learning_steps: i64,
    pub reps: i64,
    pub lapses: i64,
    pub state: i64,
    pub last_review: Option<i64>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CardView {
    pub id: String,
    pub note_id: String,
    pub deck_id: String,
    pub deck_name: String,
    pub kind: String,
    pub front: String,
    pub back: String,
    pub tags: String,
    #[serde(default)]
    pub case_sensitive: Option<bool>,
    #[serde(default)]
    pub ignore_whitespace: Option<bool>,
    #[serde(default)]
    pub occlusions: Option<Vec<Occlusion>>,
    #[serde(default)]
    pub hint: String,
    pub cloze_index: i64,
    #[serde(flatten)]
    pub scheduling: SchedulingState,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ActivityDay {
    pub date: String,
    pub count: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScoreCard {
    pub due: i64,
    pub stability: f64,
    pub stability_fast: f64,
    pub difficulty: f64,
    pub last_review: Option<i64>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScoreInputs {
    pub cards: Vec<ScoreCard>,
    pub active_days: i64,
    pub window_days: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Dashboard {
    pub due_today: i64,
    pub streak: i64,
    pub retention: f64,
    pub total_reviews: i64,
    pub active_days: i64,
    pub activity: Vec<ActivityDay>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Settings {
    pub new_cards_per_day: i64,
    pub desired_retention: f64,
    pub theme: String,
    pub language: String,
    pub ai_base_url: String,
    pub ai_model: String,
    pub ai_prompt: String,
    pub sync_base_url: String,
    pub notifications_enabled: bool,
    pub notification_hour: i64,
    pub notification_minute: i64,
    pub notification_skip_weekends: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NotificationDigest {
    pub due_count: i64,
    pub deck_count: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NotificationState {
    pub scheduled_for: Option<i64>,
    pub content_hash: Option<String>,
    pub request_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NotificationRequest {
    pub request_id: String,
    pub scheduled_for: i64,
    pub title: String,
    pub body: String,
    pub url: String,
    pub content_hash: String,
}

#[derive(Debug, Clone)]
pub enum NotificationAction {
    Schedule(NotificationRequest),
    Cancel(String),
    None,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ImportSummary {
    pub decks: usize,
    pub notes: usize,
    pub cards: usize,
    pub media: usize,
    pub warnings: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct CardSeed {
    pub cloze_index: i64,
    pub scheduling: SchedulingState,
}

#[derive(Debug, Clone)]
pub struct ImportedNote {
    pub deck_name: String,
    pub note: NoteInput,
    pub cards: Vec<CardSeed>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct McpConfig {
    pub enabled: bool,
    pub port: u16,
    /// Only the tools these allow are offered to MCP clients.
    pub permissions: Vec<McpPermission>,
}

/// One thing an MCP client may do; every tool needs exactly one.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum McpPermission {
    ReadDecks,
    CreateDecks,
    UpdateDecks,
    DeleteDecks,
    ReadFolders,
    CreateFolders,
    UpdateFolders,
    DeleteFolders,
    ReadCards,
    CreateCards,
    UpdateCards,
    DeleteCards,
    ReadStatistics,
}
