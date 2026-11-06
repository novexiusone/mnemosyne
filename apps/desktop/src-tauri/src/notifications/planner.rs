use crate::models::{
    NotificationAction, NotificationDigest, NotificationRequest, NotificationState, Settings,
};
use chrono::{Datelike, Local, TimeZone};
use uuid::Uuid;

pub fn plan(
    settings: &Settings,
    digest: NotificationDigest,
    state: NotificationState,
    now: i64,
) -> NotificationAction {
    if !settings.notifications_enabled || digest.due_count == 0 {
        return state
            .request_id
            .map_or(NotificationAction::None, NotificationAction::Cancel);
    }
    let scheduled_for = next_daily(
        now,
        settings.notification_hour,
        settings.notification_minute,
        settings.notification_skip_weekends,
    );
    let content_hash = format!(
        "{}:{}:{}",
        digest.due_count, digest.deck_count, scheduled_for
    );
    if state.scheduled_for == Some(scheduled_for)
        && state.content_hash.as_deref() == Some(&content_hash)
        && state.request_id.is_some()
    {
        return NotificationAction::None;
    }
    let body = match (
        settings.language.as_str(),
        digest.due_count,
        digest.deck_count,
    ) {
        ("de", 1, 1) => "1 Karte in 1 Deck wartet auf dich.".into(),
        ("de", count, 1) => format!("{count} Karten in 1 Deck warten auf dich."),
        ("de", count, decks) => format!("{count} Karten in {decks} Decks warten auf dich."),
        (_, 1, 1) => "1 card in 1 deck is ready for review.".into(),
        (_, count, 1) => format!("{count} cards in 1 deck are ready for review."),
        (_, count, decks) => format!("{count} cards in {decks} decks are ready for review."),
    };
    NotificationAction::Schedule(NotificationRequest {
        request_id: Uuid::new_v4().to_string(),
        scheduled_for,
        title: "Mnemosyne".into(),
        body,
        url: "mnemosyne://review".into(),
        content_hash,
    })
}

fn next_daily(now: i64, hour: i64, minute: i64, skip_weekends: bool) -> i64 {
    let current = Local
        .timestamp_millis_opt(now)
        .single()
        .unwrap_or_else(Local::now);
    let mut candidate = Local
        .with_ymd_and_hms(
            current.year(),
            current.month(),
            current.day(),
            hour as u32,
            minute as u32,
            0,
        )
        .single()
        .unwrap_or(current);
    if candidate <= current {
        candidate += chrono::Duration::days(1);
    }
    if skip_weekends {
        while matches!(candidate.weekday().num_days_from_sunday(), 0 | 6) {
            candidate += chrono::Duration::days(1);
        }
    }
    candidate.timestamp_millis()
}
