use super::Db;
use crate::error::AppError;
use crate::models::{ScoreCard, ScoreInputs};
use chrono::{Duration, Local, NaiveDate};
use rusqlite::{params, OptionalExtension};

const WINDOW_DAYS: i64 = 14;

fn day_key(day: NaiveDate) -> String {
    day.format("%Y-%m-%d").to_string()
}

impl Db {
    /// The learned cards and recent activity the 0-100 score is calculated from.
    pub fn score_inputs(&self) -> Result<ScoreInputs, AppError> {
        let mut statement = self.conn.prepare(
            r#"SELECT c.due, c.stability, c.stability_fast, c.difficulty, c.last_review
               FROM cards c
               JOIN notes n ON n.id = c.note_id
               JOIN decks d ON d.id = c.deck_id
               WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL AND d.deleted_at IS NULL
                 AND c.state != 0"#,
        )?;
        let cards = statement
            .query_map([], |row| {
                Ok(ScoreCard {
                    due: row.get(0)?,
                    stability: row.get(1)?,
                    stability_fast: row.get(2)?,
                    difficulty: row.get(3)?,
                    last_review: row.get(4)?,
                })
            })?
            .collect::<Result<Vec<_>, _>>()?;
        let window_start = Local::now().date_naive() - Duration::days(WINDOW_DAYS - 1);
        let active_days = self.conn.query_row(
            r#"SELECT COUNT(DISTINCT date(reviewed_at/1000, 'unixepoch', 'localtime'))
               FROM review_logs
               WHERE date(reviewed_at/1000, 'unixepoch', 'localtime') >= ?1"#,
            [day_key(window_start)],
            |row| row.get(0),
        )?;
        Ok(ScoreInputs {
            cards,
            active_days,
            window_days: WINDOW_DAYS,
        })
    }

    /// Stores today's score and returns the change to the score of seven to thirteen days ago,
    /// so a stale snapshot never counts as "this week".
    pub fn record_score(&self, value: i64) -> Result<Option<i64>, AppError> {
        self.record_score_on(Local::now().date_naive(), value)
    }

    fn record_score_on(&self, today: NaiveDate, value: i64) -> Result<Option<i64>, AppError> {
        self.conn.execute(
            "INSERT OR REPLACE INTO score_snapshots(day, value) VALUES (?1, ?2)",
            params![day_key(today), value],
        )?;
        let previous: Option<i64> = self
            .conn
            .query_row(
                "SELECT value FROM score_snapshots WHERE day <= ?1 AND day > ?2 ORDER BY day DESC LIMIT 1",
                params![
                    day_key(today - Duration::days(7)),
                    day_key(today - Duration::days(14))
                ],
                |row| row.get(0),
            )
            .optional()?;
        Ok(previous.map(|score| value - score))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn db() -> (tempfile::TempDir, Db) {
        let directory = tempfile::tempdir().unwrap();
        let db = Db::new(directory.path().join("t.db"), directory.path().join("m")).unwrap();
        (directory, db)
    }

    fn day(number: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(2026, 11, number).unwrap()
    }

    #[test]
    fn weekly_change_needs_a_snapshot_at_least_a_week_old() {
        let (_directory, db) = db();
        assert_eq!(db.record_score_on(day(1), 60).unwrap(), None);
        assert_eq!(db.record_score_on(day(7), 70).unwrap(), None);
        assert_eq!(db.record_score_on(day(8), 75).unwrap(), Some(15));
    }

    #[test]
    fn a_snapshot_two_weeks_old_is_too_stale_to_compare() {
        let (_directory, db) = db();
        db.record_score_on(day(1), 60).unwrap();
        assert_eq!(db.record_score_on(day(15), 75).unwrap(), None);
    }

    #[test]
    fn new_cards_do_not_count_towards_the_score() {
        let (_directory, db) = db();
        let inputs = db.score_inputs().unwrap();
        assert!(inputs.cards.is_empty());
        assert_eq!(inputs.active_days, 0);
        assert_eq!(inputs.window_days, WINDOW_DAYS);
    }
}
