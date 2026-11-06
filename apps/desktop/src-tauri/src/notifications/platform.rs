use crate::error::AppError;
use crate::models::NotificationRequest;
use tauri::AppHandle;

#[cfg(not(target_os = "macos"))]
use tauri_plugin_notification::NotificationExt;
#[cfg(target_os = "macos")]
use tauri_plugin_shell::ShellExt;

#[cfg(target_os = "macos")]
extern "C" {
    fn mnemosyne_install_notification_delegate();
}

pub fn install_delegate() {
    #[cfg(target_os = "macos")]
    if is_bundled() {
        unsafe {
            mnemosyne_install_notification_delegate();
        }
    }
}

pub async fn schedule(
    app: &AppHandle,
    request: &NotificationRequest,
    now: i64,
) -> Result<(), AppError> {
    #[cfg(target_os = "macos")]
    {
        if !is_bundled() {
            return Ok(());
        }
        let seconds = (request.scheduled_for - now) / 1000;
        return sidecar(
            app,
            &[
                "schedule",
                &request.title,
                &request.body,
                &request.url,
                &request.request_id,
                &seconds.to_string(),
            ],
        )
        .await;
    }
    #[cfg(not(target_os = "macos"))]
    {
        if request.scheduled_for - now > 60_000 {
            return Err(AppError::Message(
                "Geplante Erinnerungen brauchen derzeit macOS.".into(),
            ));
        }
        app.notification()
            .builder()
            .title(&request.title)
            .body(&request.body)
            .show()
            .map_err(|error| AppError::Message(error.to_string()))
    }
}

pub async fn cancel(app: &AppHandle, request_id: &str) -> Result<(), AppError> {
    #[cfg(target_os = "macos")]
    {
        if !is_bundled() {
            return Ok(());
        }
        return sidecar(app, &["cancel", request_id]).await;
    }
    #[cfg(not(target_os = "macos"))]
    {
        let _ = (app, request_id);
        Ok(())
    }
}

#[cfg(target_os = "macos")]
fn is_bundled() -> bool {
    std::env::current_exe()
        .ok()
        .is_some_and(|path| path.to_string_lossy().contains(".app/Contents/MacOS"))
}

#[cfg(target_os = "macos")]
async fn sidecar(app: &AppHandle, arguments: &[&str]) -> Result<(), AppError> {
    let output = app
        .shell()
        .sidecar("mnemosyne-notifications")
        .map_err(|error| AppError::Message(error.to_string()))?
        .args(arguments)
        .output()
        .await
        .map_err(|error| AppError::Message(error.to_string()))?;
    if output.status.success() {
        Ok(())
    } else {
        let detail = String::from_utf8_lossy(&output.stderr).trim().to_string();
        Err(AppError::Message(if detail.is_empty() {
            "Benachrichtigungen wurden in den macOS-Einstellungen nicht erlaubt.".into()
        } else {
            detail
        }))
    }
}
