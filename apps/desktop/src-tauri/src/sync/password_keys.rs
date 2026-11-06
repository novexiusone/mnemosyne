use crate::error::AppError;
use argon2::{Algorithm, Argon2, Params, Version};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
use sha2::{Digest, Sha256};

/// Two independent values derived from the password on this device: `auth_key`
/// replaces the password when talking to the server, so the server never sees
/// what `wrapping_key`, which protects the content key, is derived from.
pub struct PasswordKeys {
    pub auth_key: String,
    pub wrapping_key: [u8; 32],
}

/// Argon2id with OWASP's minimum parameters, shared with the mobile app. The
/// salt comes from the email, because it must be known before signing in.
pub fn derive(email: &str, password: &str) -> Result<PasswordKeys, AppError> {
    if !(12..=128).contains(&password.len()) {
        return Err(AppError::Message(
            "Das Passwort braucht 12 bis 128 Zeichen.".into(),
        ));
    }
    let salt = Sha256::digest(format!(
        "mnemosyne-password-v1\n{}",
        email.trim().to_lowercase()
    ));
    let params = Params::new(19_456, 2, 1, Some(64))
        .map_err(|error| AppError::Message(error.to_string()))?;
    let mut output = [0_u8; 64];
    Argon2::new(Algorithm::Argon2id, Version::V0x13, params)
        .hash_password_into(password.as_bytes(), &salt, &mut output)
        .map_err(|error| AppError::Message(error.to_string()))?;
    let (auth_key, wrapping_key) = output.split_at(32);
    let mut keys = PasswordKeys {
        auth_key: URL_SAFE_NO_PAD.encode(auth_key),
        wrapping_key: [0; 32],
    };
    keys.wrapping_key.copy_from_slice(wrapping_key);
    Ok(keys)
}

#[cfg(test)]
mod tests {
    use super::derive;

    #[test]
    fn email_case_does_not_change_the_keys_but_the_password_does() {
        let first = derive("Person@Example.com ", "correct-horse-42").unwrap();
        let same = derive("person@example.com", "correct-horse-42").unwrap();
        let other = derive("person@example.com", "another-horse-42").unwrap();
        assert_eq!(first.auth_key, same.auth_key);
        assert_ne!(first.auth_key, other.auth_key);
        assert!(derive("person@example.com", "short").is_err());
    }

    /// The mobile app's tests check the same values.
    #[test]
    fn known_password_derives_known_keys() {
        let keys = derive("Person@Example.com", "correct-horse-42").unwrap();
        assert_eq!(keys.auth_key, "dPUCwV1RQvDQwxlo9XVrk50WQvFVq88xKVb5dRq_huA");
        assert_eq!(keys.wrapping_key[..4], [195, 175, 122, 58]);
    }
}
