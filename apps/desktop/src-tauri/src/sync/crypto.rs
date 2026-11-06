use super::client::{SyncChange, SyncChangeInput};
use crate::error::AppError;
use crate::secrets;
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
use chacha20poly1305::{
    aead::{Aead, AeadCore, KeyInit, OsRng, Payload},
    XChaCha20Poly1305, XNonce,
};
use serde_json::Value;

const WRAP_CONTEXT: &str = "mnemosyne-content-key-v1";
const ALGORITHM: &str = "XChaCha20-Poly1305";
const KEY_VERSION: i64 = 1;
const SCHEMA_VERSION: i64 = 1;

/// The account's content key, stored in the keychain. The server only ever
/// holds a copy wrapped with a key derived from the password.
pub struct ContentKey([u8; 32]);

impl ContentKey {
    pub fn generate() -> Self {
        Self(XChaCha20Poly1305::generate_key(&mut OsRng).into())
    }

    fn parse(encoded: &str) -> Result<Self, AppError> {
        URL_SAFE_NO_PAD
            .decode(encoded)
            .ok()
            .and_then(|bytes| <[u8; 32]>::try_from(bytes).ok())
            .map(Self)
            .ok_or_else(|| AppError::Message("Der gespeicherte Schlüssel ist ungültig.".into()))
    }

    pub fn stored() -> Result<Option<Self>, AppError> {
        secrets::get(secrets::CONTENT_KEY)?
            .map(|value| Self::parse(&value))
            .transpose()
    }

    pub fn save(&self) -> Result<(), AppError> {
        secrets::set(secrets::CONTENT_KEY, &URL_SAFE_NO_PAD.encode(self.0))
    }

    pub fn forget() -> Result<(), AppError> {
        secrets::delete(secrets::CONTENT_KEY)
    }

    /// This key encrypted with `wrapping_key`, for storing on the server.
    pub fn wrap(&self, wrapping_key: &[u8; 32]) -> Result<String, AppError> {
        let nonce = XChaCha20Poly1305::generate_nonce(&mut OsRng);
        let ciphertext = XChaCha20Poly1305::new(wrapping_key.into())
            .encrypt(
                &nonce,
                Payload {
                    msg: &self.0,
                    aad: WRAP_CONTEXT.as_bytes(),
                },
            )
            .map_err(|_| AppError::Message("Verschlüsselung fehlgeschlagen.".into()))?;
        Ok(URL_SAFE_NO_PAD.encode([nonce.as_slice(), &ciphertext].concat()))
    }

    pub fn unwrap(wrapped: &str, wrapping_key: &[u8; 32]) -> Result<Self, AppError> {
        let failed =
            || AppError::Message("Der Schlüssel des Kontos ließ sich nicht öffnen.".into());
        let bytes = URL_SAFE_NO_PAD.decode(wrapped).map_err(|_| failed())?;
        if bytes.len() <= 24 {
            return Err(failed());
        }
        let (nonce, ciphertext) = bytes.split_at(24);
        let key = XChaCha20Poly1305::new(wrapping_key.into())
            .decrypt(
                XNonce::from_slice(nonce),
                Payload {
                    msg: ciphertext,
                    aad: WRAP_CONTEXT.as_bytes(),
                },
            )
            .map_err(|_| failed())?;
        <[u8; 32]>::try_from(key).map(Self).map_err(|_| failed())
    }

    pub(super) fn encrypt(
        &self,
        entity_type: &str,
        entity_id: &str,
        base_version: i64,
        payload: &Value,
    ) -> Result<SyncChangeInput, AppError> {
        self.encrypt_record(entity_type, entity_id, base_version, payload, false)
    }

    pub(super) fn encrypt_record(
        &self,
        entity_type: &str,
        entity_id: &str,
        base_version: i64,
        payload: &Value,
        deleted: bool,
    ) -> Result<SyncChangeInput, AppError> {
        let nonce = XChaCha20Poly1305::generate_nonce(&mut OsRng);
        let aad = associated_data(entity_type, entity_id, deleted);
        let ciphertext = self
            .cipher()
            .encrypt(
                &nonce,
                Payload {
                    msg: &serde_json::to_vec(payload)?,
                    aad: aad.as_bytes(),
                },
            )
            .map_err(|_| AppError::Message("Verschlüsselung fehlgeschlagen.".into()))?;
        Ok(SyncChangeInput {
            entity_id: entity_id.into(),
            entity_type: entity_type.into(),
            base_version,
            algorithm: ALGORITHM.into(),
            ciphertext: URL_SAFE_NO_PAD.encode(ciphertext),
            nonce: URL_SAFE_NO_PAD.encode(nonce),
            key_version: KEY_VERSION,
            schema_version: SCHEMA_VERSION,
            deleted,
        })
    }

    pub(super) fn decrypt(&self, change: &SyncChange) -> Result<Value, AppError> {
        let failed = || {
            AppError::Message(
                "Synchronisierte Daten lassen sich mit dem Schlüssel dieses Kontos nicht entschlüsseln.".into(),
            )
        };
        if change.algorithm != ALGORITHM
            || change.key_version != KEY_VERSION
            || change.schema_version != SCHEMA_VERSION
        {
            return Err(failed());
        }
        let nonce = URL_SAFE_NO_PAD
            .decode(&change.nonce)
            .ok()
            .filter(|nonce| nonce.len() == 24)
            .ok_or_else(failed)?;
        let ciphertext = URL_SAFE_NO_PAD
            .decode(&change.ciphertext)
            .map_err(|_| failed())?;
        let aad = associated_data(&change.entity_type, &change.entity_id, change.deleted);
        let cleartext = self
            .cipher()
            .decrypt(
                XNonce::from_slice(&nonce),
                Payload {
                    msg: &ciphertext,
                    aad: aad.as_bytes(),
                },
            )
            .map_err(|_| failed())?;
        serde_json::from_slice(&cleartext).map_err(|_| failed())
    }

    fn cipher(&self) -> XChaCha20Poly1305 {
        XChaCha20Poly1305::new(&self.0.into())
    }
}

/// Binds each ciphertext to its envelope; identical to the mobile app.
fn associated_data(entity_type: &str, entity_id: &str, deleted: bool) -> String {
    format!(
        "mnemosyne-v1\n{entity_type}\n{entity_id}\n{KEY_VERSION}\n{SCHEMA_VERSION}\n{}",
        u8::from(deleted)
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn as_change(input: SyncChangeInput) -> SyncChange {
        SyncChange {
            entity_id: input.entity_id,
            entity_type: input.entity_type,
            version: 1,
            algorithm: input.algorithm,
            ciphertext: input.ciphertext,
            nonce: input.nonce,
            key_version: input.key_version,
            schema_version: input.schema_version,
            deleted: input.deleted,
        }
    }

    #[test]
    fn encrypted_payloads_round_trip_and_bind_their_envelope() {
        let key = ContentKey::generate();
        let payload = json!({"id": "default", "model": "gpt-5"});
        let change = as_change(key.encrypt("ai_config", "default", 0, &payload).unwrap());

        assert_eq!(key.decrypt(&change).unwrap(), payload);
        let moved = SyncChange {
            entity_id: "other".into(),
            ..change.clone()
        };
        assert!(key.decrypt(&moved).is_err());
        assert!(ContentKey::generate().decrypt(&change).is_err());
    }

    #[test]
    fn a_wrapped_key_opens_only_with_its_wrapping_key() {
        let key = ContentKey::generate();
        let wrapped = key.wrap(&[7; 32]).unwrap();
        assert_eq!(ContentKey::unwrap(&wrapped, &[7; 32]).unwrap().0, key.0);
        assert!(ContentKey::unwrap(&wrapped, &[8; 32]).is_err());
    }
}
