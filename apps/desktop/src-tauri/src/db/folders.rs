use super::shared::now;
use super::Db;
use crate::error::AppError;
use crate::models::{DeckFolder, DeckFolderInput};
use rusqlite::{params, OptionalExtension, Row};
use uuid::Uuid;

impl Db {
    pub fn list_folders(&self) -> Result<Vec<DeckFolder>, AppError> {
        let mut statement = self.conn.prepare(
            "SELECT id, name, icon, position, created_at, updated_at, parent_id FROM deck_folders WHERE deleted_at IS NULL ORDER BY position, name COLLATE NOCASE",
        )?;
        let folders = statement
            .query_map([], map_folder)?
            .collect::<Result<Vec<_>, _>>()?;
        Ok(folders)
    }

    pub fn create_folder(&self, input: DeckFolderInput) -> Result<DeckFolder, AppError> {
        validate_folder(&input)?;
        let id = Uuid::new_v4().to_string();
        let timestamp = now();
        let position: i64 = self.conn.query_row(
            "SELECT COALESCE(MAX(position), -1) + 1 FROM deck_folders WHERE deleted_at IS NULL",
            [],
            |row| row.get(0),
        )?;
        self.conn.execute(
            "INSERT INTO deck_folders(id, name, icon, position, created_at, updated_at, parent_id) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
            params![id, input.name.trim(), input.icon.unwrap_or_default(), position, timestamp, timestamp, input.parent_id],
        )?;
        self.folder(&id)
    }

    pub fn update_folder(&self, id: &str, input: DeckFolderInput) -> Result<DeckFolder, AppError> {
        validate_folder(&input)?;
        self.conn.execute(
            "UPDATE deck_folders SET name=?1, icon=?2, updated_at=?3 WHERE id=?4 AND deleted_at IS NULL",
            params![input.name.trim(), input.icon.unwrap_or_default(), now(), id],
        )?;
        self.folder(id)
    }

    /// Moves a folder below another one, or to the top level with `None`.
    pub fn move_folder(&self, id: &str, parent_id: Option<String>) -> Result<DeckFolder, AppError> {
        let folders = self.list_folders()?;
        let mut ancestor = parent_id.as_deref();
        while let Some(current) = ancestor {
            if current == id {
                return Err(AppError::Message(
                    "Ein Ordner kann nicht in sich selbst verschoben werden.".into(),
                ));
            }
            ancestor = folders
                .iter()
                .find(|folder| folder.id == current)
                .and_then(|folder| folder.parent_id.as_deref());
        }
        self.conn.execute(
            "UPDATE deck_folders SET parent_id=?1, updated_at=?2 WHERE id=?3 AND deleted_at IS NULL",
            params![parent_id, now(), id],
        )?;
        self.folder(id)
    }

    /// The folder's decks and subfolders move up to its parent instead of being lost.
    pub fn delete_folder(&self, id: &str) -> Result<(), AppError> {
        let timestamp = now();
        let tx = self.conn.unchecked_transaction()?;
        let parent: Option<String> = tx
            .query_row(
                "SELECT parent_id FROM deck_folders WHERE id=?1",
                [id],
                |row| row.get(0),
            )
            .optional()?
            .flatten();
        tx.execute(
            "UPDATE deck_folders SET deleted_at=?1 WHERE id=?2",
            params![timestamp, id],
        )?;
        tx.execute(
            "UPDATE decks SET folder_id=?1, updated_at=?2 WHERE folder_id=?3",
            params![parent, timestamp, id],
        )?;
        tx.execute(
            "UPDATE deck_folders SET parent_id=?1, updated_at=?2 WHERE parent_id=?3 AND deleted_at IS NULL",
            params![parent, timestamp, id],
        )?;
        tx.commit()?;
        Ok(())
    }

    pub fn reorder_folders(&self, ids: Vec<String>) -> Result<(), AppError> {
        let tx = self.conn.unchecked_transaction()?;
        for (position, id) in ids.iter().enumerate() {
            tx.execute(
                "UPDATE deck_folders SET position=?1, updated_at=?2 WHERE id=?3 AND deleted_at IS NULL",
                params![position as i64, now(), id],
            )?;
        }
        tx.commit()?;
        Ok(())
    }

    fn folder(&self, id: &str) -> Result<DeckFolder, AppError> {
        self.list_folders()?
            .into_iter()
            .find(|folder| folder.id == id)
            .ok_or_else(|| AppError::Message("Ordner nicht gefunden.".into()))
    }
}

fn validate_folder(input: &DeckFolderInput) -> Result<(), AppError> {
    if input.name.trim().is_empty() {
        return Err(AppError::Message("Bitte gib einen Ordnernamen ein.".into()));
    }
    Ok(())
}

fn map_folder(row: &Row<'_>) -> rusqlite::Result<DeckFolder> {
    Ok(DeckFolder {
        id: row.get(0)?,
        name: row.get(1)?,
        icon: row.get(2)?,
        position: row.get(3)?,
        created_at: row.get(4)?,
        updated_at: row.get(5)?,
        parent_id: row.get(6)?,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn db() -> (tempfile::TempDir, Db) {
        let directory = tempfile::tempdir().unwrap();
        let db = Db::new(directory.path().join("t.db"), directory.path().join("m")).unwrap();
        (directory, db)
    }

    fn input(name: &str, parent_id: Option<&str>) -> DeckFolderInput {
        DeckFolderInput {
            name: name.into(),
            icon: None,
            parent_id: parent_id.map(str::to_string),
        }
    }

    #[test]
    fn a_folder_cannot_move_into_its_own_subfolder() {
        let (_directory, db) = db();
        let top = db.create_folder(input("Oben", None)).unwrap();
        let child = db.create_folder(input("Mitte", Some(&top.id))).unwrap();
        let grandchild = db.create_folder(input("Unten", Some(&child.id))).unwrap();
        assert!(db
            .move_folder(&top.id, Some(grandchild.id.clone()))
            .is_err());
        assert!(db.move_folder(&top.id, Some(top.id.clone())).is_err());
        assert_eq!(
            db.move_folder(&grandchild.id, None).unwrap().parent_id,
            None
        );
    }

    #[test]
    fn deleting_a_folder_moves_its_contents_up() {
        let (_directory, db) = db();
        let top = db.create_folder(input("Oben", None)).unwrap();
        let middle = db.create_folder(input("Mitte", Some(&top.id))).unwrap();
        let bottom = db.create_folder(input("Unten", Some(&middle.id))).unwrap();
        db.delete_folder(&middle.id).unwrap();
        let folders = db.list_folders().unwrap();
        assert_eq!(folders.len(), 2);
        let moved = folders
            .iter()
            .find(|folder| folder.id == bottom.id)
            .unwrap();
        assert_eq!(moved.parent_id.as_deref(), Some(top.id.as_str()));
    }
}
