use super::client::SyncClient;
use super::crypto::ContentKey;
use crate::error::AppError;

/// Makes the account's content key available after signing in: it is opened
/// from the server's wrapped copy, or wrapped and uploaded when there is none
/// yet, as for a new account or after a password reset.
pub async fn set_up(client: &SyncClient, wrapping_key: &[u8; 32]) -> Result<(), AppError> {
    if let Some(wrapped) = client.wrapped_content_key().await? {
        return ContentKey::unwrap(&wrapped, wrapping_key)?.save();
    }
    let key = local_key_for_account(client).await?;
    key.save()?;
    if !client
        .store_wrapped_content_key(&key.wrap(wrapping_key)?)
        .await?
    {
        // Another device was faster; its key is the account's key.
        let wrapped = client
            .wrapped_content_key()
            .await?
            .ok_or_else(|| AppError::Message("Leere Antwort vom Sync-Server.".into()))?;
        ContentKey::unwrap(&wrapped, wrapping_key)?.save()?;
    }
    Ok(())
}

async fn local_key_for_account(client: &SyncClient) -> Result<ContentKey, AppError> {
    let stored = ContentKey::stored()?;
    let page = client.pull(None).await?;
    let Some(change) = page.changes.first() else {
        return Ok(stored.unwrap_or_else(ContentKey::generate));
    };
    stored
        .filter(|key| key.decrypt(change).is_ok())
        .ok_or_else(|| {
            AppError::Message(
                "Deine synchronisierten Daten lassen sich nicht mehr öffnen: Das Passwort wurde zurückgesetzt und kein Gerät hat den Schlüssel noch.".into(),
            )
        })
}
