use super::shared::{map_card, now, CARD_SELECT};
use super::Db;
use crate::error::AppError;
use crate::models::{CardView, SchedulingState};
use rusqlite::{params, OptionalExtension};
use std::collections::HashMap;

impl Db {
    pub fn review_queue(&self, deck_id: Option<String>) -> Result<Vec<CardView>, AppError> {
        let sql = format!("{CARD_SELECT} WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL AND d.deleted_at IS NULL
             AND (c.state=0 OR c.due<=?1) ORDER BY CASE WHEN c.state=0 THEN 1 ELSE 0 END, c.due, c.id");
        let mut statement = self.conn.prepare(&sql)?;
        let cards = statement
            .query_map([now()], map_card)?
            .collect::<Result<Vec<_>, _>>()?;
        let mut used = HashMap::<String, i64>::new();
        let mut statement = self.conn.prepare(
            r#"SELECT c.deck_id, COUNT(DISTINCT r.card_id) FROM review_logs r JOIN cards c ON c.id=r.card_id
               WHERE r.previous_state=0 AND date(r.reviewed_at/1000, 'unixepoch', 'localtime')=date('now', 'localtime')
               GROUP BY c.deck_id"#,
        )?;
        for entry in statement.query_map([], |row| {
            Ok((row.get::<_, String>(0)?, row.get::<_, i64>(1)?))
        })? {
            let (id, count) = entry?;
            used.insert(id, count);
        }
        let limits = self
            .list_decks()?
            .into_iter()
            .map(|deck| (deck.id, deck.new_cards_per_day))
            .collect::<HashMap<_, _>>();
        let mut introduced = HashMap::<String, i64>::new();
        Ok(cards
            .into_iter()
            .filter(|card| deck_id.as_ref().is_none_or(|id| id == &card.deck_id))
            .filter(|card| {
                if card.scheduling.state != 0 {
                    return true;
                }
                let limit = limits.get(&card.deck_id).copied().unwrap_or(20);
                let remaining = (limit - used.get(&card.deck_id).copied().unwrap_or(0)).max(0);
                let position = introduced.entry(card.deck_id.clone()).or_insert(0);
                let allowed = *position < remaining;
                *position += 1;
                allowed
            })
            .collect())
    }

    pub fn card(&self, id: &str) -> Result<CardView, AppError> {
        let sql = format!(
            "{CARD_SELECT} WHERE c.id=?1 AND c.deleted_at IS NULL AND n.deleted_at IS NULL"
        );
        self.conn
            .query_row(&sql, [id], map_card)
            .optional()?
            .ok_or_else(|| AppError::Message("Lernkarte nicht gefunden.".into()))
    }

    pub fn record_review(
        &self,
        card_id: &str,
        rating: i64,
        review_duration_ms: i64,
        previous: SchedulingState,
        next: SchedulingState,
        reviewed_at: i64,
    ) -> Result<CardView, AppError> {
        if !(1..=4).contains(&rating) {
            return Err(AppError::Message("Ungültige Bewertung.".into()));
        }
        let current = self.card(card_id)?.scheduling;
        if current.due != previous.due
            || current.reps != previous.reps
            || current.state != previous.state
        {
            return Err(AppError::Message(
                "Die Karte wurde inzwischen geändert. Lade die Wiederholung neu.".into(),
            ));
        }
        let previous_json = serde_json::to_string(&previous)?;
        let next_json = serde_json::to_string(&next)?;
        let tx = self.conn.unchecked_transaction()?;
        tx.execute(
            r#"UPDATE cards SET due=?1, stability=?2, stability_fast=?3, difficulty=?4,
               elapsed_days=?5, scheduled_days=?6, learning_steps=?7, reps=?8, lapses=?9,
               state=?10, last_review=?11 WHERE id=?12"#,
            params![
                next.due,
                next.stability,
                next.stability_fast,
                next.difficulty,
                next.elapsed_days,
                next.scheduled_days,
                next.learning_steps,
                next.reps,
                next.lapses,
                next.state,
                next.last_review,
                card_id
            ],
        )?;
        tx.execute(
            "INSERT INTO review_logs(sync_id, card_id, rating, review_duration_ms, reviewed_at, previous_state, previous_json, next_json) VALUES (?1,?2,?3,?4,?5,?6,?7,?8)",
            params![uuid::Uuid::new_v4().to_string(), card_id, rating, review_duration_ms.max(0), reviewed_at, previous.state, previous_json, next_json],
        )?;
        tx.commit()?;
        self.card(card_id)
    }
}
