pub mod planner;
mod platform;

use crate::db::{now, Db};
use crate::error::AppError;
use crate::models::{NotificationAction, NotificationRequest};
use std::sync::Mutex;
use tauri::{AppHandle, Manager};
use uuid::Uuid;

pub use platform::install_delegate;

pub async fn sync(app: &AppHandle) -> Result<(), AppError> {
    let (settings, digest, state) = {
        let state = app.state::<Mutex<Db>>();
        let db = state
            .lock()
            .map_err(|error| AppError::Message(error.to_string()))?;
        let timestamp = now();
        (
            db.settings()?,
            db.notification_digest(timestamp)?,
            db.notification_state()?,
        )
    };
    match planner::plan(&settings, digest, state.clone(), now()) {
        NotificationAction::Schedule(request) => {
            if let Some(previous) = state
                .request_id
                .filter(|previous| previous != &request.request_id)
            {
                platform::cancel(app, &previous).await?;
            }
            platform::schedule(app, &request, now()).await?;
            let state = app.state::<Mutex<Db>>();
            let db = state
                .lock()
                .map_err(|error| AppError::Message(error.to_string()))?;
            db.save_notification_state(
                Some(request.scheduled_for),
                Some(&request.content_hash),
                Some(&request.request_id),
            )?;
        }
        NotificationAction::Cancel(request_id) => {
            platform::cancel(app, &request_id).await?;
            let state = app.state::<Mutex<Db>>();
            let db = state
                .lock()
                .map_err(|error| AppError::Message(error.to_string()))?;
            db.save_notification_state(None, None, None)?;
        }
        NotificationAction::None => {}
    }
    Ok(())
}

pub async fn send_test(app: &AppHandle) -> Result<(), AppError> {
    let language = {
        let state = app.state::<Mutex<Db>>();
        let db = state
            .lock()
            .map_err(|error| AppError::Message(error.to_string()))?;
        db.settings()?.language
    };
    let body = if language == "de" {
        "Deine Erinnerungen funktionieren. Öffne die Wiederholung über diese Benachrichtigung."
            .into()
    } else {
        "Your reminders are working. Open the review through this notification.".into()
    };
    let request = NotificationRequest {
        request_id: Uuid::new_v4().to_string(),
        scheduled_for: now() + 5_000,
        title: "Mnemosyne".into(),
        body,
        url: "mnemosyne://review".into(),
        content_hash: "test".into(),
    };
    platform::schedule(app, &request, now()).await
}
