use sqlx::SqlitePool;

/// Deletes rows that can no longer be used: sessions whose refresh token
/// expired, devices left without sessions, spent or expired recovery tokens
/// and old idempotency receipts. Returns the number of deleted rows.
pub async fn purge_expired(
    pool: &SqlitePool,
    now: i64,
    receipt_retention_ms: i64,
) -> Result<u64, sqlx::Error> {
    let mut transaction = pool.begin().await?;
    let mut deleted = 0;
    for (statement, cutoff) in [
        ("DELETE FROM sessions WHERE refresh_expires_at <= ?", now),
        (
            "DELETE FROM session_families WHERE created_at <= ? AND NOT EXISTS (SELECT 1 FROM sessions WHERE sessions.family_id = session_families.id)",
            now,
        ),
        (
            "DELETE FROM recovery_tokens WHERE used_at IS NOT NULL OR expires_at <= ?",
            now,
        ),
        (
            "DELETE FROM mutation_receipts WHERE created_at <= ?",
            now - receipt_retention_ms,
        ),
        (
            "DELETE FROM devices WHERE created_at <= ? AND NOT EXISTS (SELECT 1 FROM session_families WHERE session_families.device_id = devices.id) AND NOT EXISTS (SELECT 1 FROM mutation_receipts WHERE mutation_receipts.device_id = devices.id)",
            now,
        ),
    ] {
        deleted += sqlx::query(statement)
            .bind(cutoff)
            .execute(&mut *transaction)
            .await?
            .rows_affected();
    }
    transaction.commit().await?;
    Ok(deleted)
}
