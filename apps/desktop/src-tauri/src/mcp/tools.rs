use crate::db::Db;
use crate::error::AppError;
use crate::models::{DeckFolderInput, DeckInput, McpPermission, NoteInput};
use rmcp::handler::server::tool::ToolRouter;
use rmcp::handler::server::wrapper::Parameters;
use rmcp::model::{CallToolResult, ContentBlock};
use rmcp::{tool, tool_handler, tool_router, ErrorData};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use std::sync::Mutex;
use tauri::{AppHandle, Emitter, Manager, Runtime};

const LIBRARY_CHANGED: &str = "library-changed";
const TOOL_PERMISSIONS: [(&str, McpPermission); 15] = [
    ("list_decks", McpPermission::ReadDecks),
    ("create_deck", McpPermission::CreateDecks),
    ("update_deck", McpPermission::UpdateDecks),
    ("delete_deck", McpPermission::DeleteDecks),
    ("list_folders", McpPermission::ReadFolders),
    ("create_folder", McpPermission::CreateFolders),
    ("update_folder", McpPermission::UpdateFolders),
    ("move_folder", McpPermission::UpdateFolders),
    ("delete_folder", McpPermission::DeleteFolders),
    ("list_notes", McpPermission::ReadCards),
    ("get_review_queue", McpPermission::ReadCards),
    ("create_notes", McpPermission::CreateCards),
    ("update_note", McpPermission::UpdateCards),
    ("delete_note", McpPermission::DeleteCards),
    ("get_dashboard", McpPermission::ReadStatistics),
];

#[derive(Deserialize, JsonSchema)]
struct DeckScope {
    /// Only this deck; omit for all decks.
    deck_id: Option<String>,
}

#[derive(Deserialize, JsonSchema)]
struct NoteQuery {
    deck_id: Option<String>,
    /// Case-insensitive text found in the front, back or tags.
    query: Option<String>,
}

#[derive(Deserialize, JsonSchema)]
struct Id {
    id: String,
}

#[derive(Deserialize, JsonSchema)]
struct UpdateDeck {
    id: String,
    deck: DeckInput,
}

#[derive(Deserialize, JsonSchema)]
struct UpdateFolder {
    id: String,
    folder: DeckFolderInput,
}

#[derive(Deserialize, JsonSchema)]
struct MoveFolder {
    id: String,
    /// The new parent folder; omit to move to the top level.
    parent_id: Option<String>,
}

#[derive(Deserialize, JsonSchema)]
struct CreateNotes {
    notes: Vec<NoteInput>,
}

#[derive(Deserialize, JsonSchema)]
struct UpdateNote {
    id: String,
    note: NoteInput,
}

#[derive(Serialize)]
struct Created {
    created: usize,
}

#[derive(Clone)]
pub struct Library<R: Runtime> {
    app: AppHandle<R>,
    tool_router: ToolRouter<Self>,
}

impl<R: Runtime> Library<R> {
    pub fn new(app: AppHandle<R>, permissions: &[McpPermission]) -> Self {
        let mut tool_router = Self::tool_router();
        for (name, permission) in TOOL_PERMISSIONS {
            if !permissions.contains(&permission) {
                tool_router.remove_route(name);
            }
        }
        Self { app, tool_router }
    }

    fn read<T: Serialize>(
        &self,
        action: impl FnOnce(&Db) -> Result<T, AppError>,
    ) -> Result<CallToolResult, ErrorData> {
        let state = self.app.state::<Mutex<Db>>();
        let db = state
            .lock()
            .map_err(|error| ErrorData::internal_error(error.to_string(), None))?;
        let value =
            action(&db).map_err(|error| ErrorData::invalid_params(error.to_string(), None))?;
        Ok(CallToolResult::success(vec![ContentBlock::json(value)?]))
    }

    fn write<T: Serialize>(
        &self,
        action: impl FnOnce(&Db) -> Result<T, AppError>,
    ) -> Result<CallToolResult, ErrorData> {
        let result = self.read(action)?;
        let _ = self.app.emit(LIBRARY_CHANGED, ());
        Ok(result)
    }
}

#[tool_router]
impl<R: Runtime> Library<R> {
    #[tool(
        description = "List all decks with their new, learning and due counts.",
        annotations(read_only_hint = true)
    )]
    fn list_decks(&self) -> Result<CallToolResult, ErrorData> {
        self.read(Db::list_decks)
    }

    #[tool(
        description = "List all deck folders.",
        annotations(read_only_hint = true)
    )]
    fn list_folders(&self) -> Result<CallToolResult, ErrorData> {
        self.read(Db::list_folders)
    }

    #[tool(
        description = "List notes, optionally of one deck and filtered by text.",
        annotations(read_only_hint = true)
    )]
    fn list_notes(
        &self,
        Parameters(NoteQuery { deck_id, query }): Parameters<NoteQuery>,
    ) -> Result<CallToolResult, ErrorData> {
        self.read(|db| db.list_notes(deck_id, query))
    }

    #[tool(
        description = "List the cards that are due or new, optionally of one deck.",
        annotations(read_only_hint = true)
    )]
    fn get_review_queue(
        &self,
        Parameters(DeckScope { deck_id }): Parameters<DeckScope>,
    ) -> Result<CallToolResult, ErrorData> {
        self.read(|db| db.review_queue(deck_id))
    }

    #[tool(
        description = "Learning statistics: cards due today, streak, retention and recent activity.",
        annotations(read_only_hint = true)
    )]
    fn get_dashboard(&self) -> Result<CallToolResult, ErrorData> {
        self.read(Db::dashboard)
    }

    #[tool(
        description = "Create a deck.",
        annotations(read_only_hint = false, destructive_hint = false)
    )]
    fn create_deck(
        &self,
        Parameters(deck): Parameters<DeckInput>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.create_deck(deck))
    }

    #[tool(
        description = "Replace the properties of a deck.",
        annotations(read_only_hint = false, destructive_hint = false)
    )]
    fn update_deck(
        &self,
        Parameters(UpdateDeck { id, deck }): Parameters<UpdateDeck>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.update_deck(&id, deck))
    }

    #[tool(
        description = "Create a deck folder, optionally inside another folder.",
        annotations(read_only_hint = false, destructive_hint = false)
    )]
    fn create_folder(
        &self,
        Parameters(folder): Parameters<DeckFolderInput>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.create_folder(folder))
    }

    #[tool(
        description = "Rename a deck folder or change its icon.",
        annotations(read_only_hint = false, destructive_hint = false)
    )]
    fn update_folder(
        &self,
        Parameters(UpdateFolder { id, folder }): Parameters<UpdateFolder>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.update_folder(&id, folder))
    }

    #[tool(
        description = "Move a folder into another folder or to the top level.",
        annotations(read_only_hint = false, destructive_hint = false)
    )]
    fn move_folder(
        &self,
        Parameters(MoveFolder { id, parent_id }): Parameters<MoveFolder>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.move_folder(&id, parent_id))
    }

    #[tool(
        description = "Create notes; each note produces its cards.",
        annotations(read_only_hint = false, destructive_hint = false)
    )]
    fn create_notes(
        &self,
        Parameters(CreateNotes { notes }): Parameters<CreateNotes>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.create_notes(notes).map(|created| Created { created }))
    }

    #[tool(
        description = "Replace the content of a note.",
        annotations(read_only_hint = false, destructive_hint = false)
    )]
    fn update_note(
        &self,
        Parameters(UpdateNote { id, note }): Parameters<UpdateNote>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.update_note(&id, note))
    }

    #[tool(
        description = "Delete a note and its cards. Review history is kept.",
        annotations(read_only_hint = false, destructive_hint = true)
    )]
    fn delete_note(
        &self,
        Parameters(Id { id }): Parameters<Id>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.delete_note(&id))
    }

    #[tool(
        description = "Delete a deck with all its notes and cards.",
        annotations(read_only_hint = false, destructive_hint = true)
    )]
    fn delete_deck(
        &self,
        Parameters(Id { id }): Parameters<Id>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.delete_deck(&id))
    }

    #[tool(
        description = "Delete a folder.",
        annotations(read_only_hint = false, destructive_hint = true)
    )]
    fn delete_folder(
        &self,
        Parameters(Id { id }): Parameters<Id>,
    ) -> Result<CallToolResult, ErrorData> {
        self.write(|db| db.delete_folder(&id))
    }
}

#[tool_handler(router = self.tool_router)]
impl<R: Runtime> rmcp::ServerHandler for Library<R> {}
