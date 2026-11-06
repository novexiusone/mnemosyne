use super::shared::now;
use super::Db;
use crate::error::AppError;
use crate::models::{ActivityDay, Dashboard};
use chrono::Local;
use std::collections::HashSet;

impl Db {
    pub fn dashboard(&self) -> Result<Dashboard, AppError> {
        let due_today = self.review_queue(None)?.len() as i64;
        let total_reviews = self
            .conn
            .query_row("SELECT COUNT(*) FROM review_logs", [], |row| row.get(0))?;
        let retention: Option<f64> = self.conn.query_row(
            "SELECT AVG(CASE WHEN rating>1 THEN 1.0 ELSE 0.0 END) FROM review_logs WHERE reviewed_at>=?1",
            [now() - 30 * 86_400_000], |row| row.get(0))?;
        let mut statement = self.conn.prepare(
            r#"SELECT date(reviewed_at/1000, 'unixepoch', 'localtime'), COUNT(*)
               FROM review_logs WHERE reviewed_at>=?1 GROUP BY 1 ORDER BY 1"#,
        )?;
        let activity = statement
            .query_map([now() - 370 * 86_400_000], |row| {
                Ok(ActivityDay {
                    date: row.get(0)?,
                    count: row.get(1)?,
                })
            })?
            .collect::<Result<Vec<_>, _>>()?;
        let dates = activity
            .iter()
            .map(|day| day.date.clone())
            .collect::<HashSet<_>>();
        let today = Local::now().date_naive();
        let mut cursor = if dates.contains(&today.to_string()) {
            today
        } else {
            today - chrono::Duration::days(1)
        };
        let mut streak = 0;
        while dates.contains(&cursor.to_string()) {
            streak += 1;
            cursor -= chrono::Duration::days(1);
        }
        Ok(Dashboard {
            due_today,
            streak,
            retention: retention.unwrap_or(0.0) * 100.0,
            total_reviews,
            active_days: activity.len() as i64,
            activity,
        })
    }
}
