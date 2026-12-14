//! The only access to the system keychain. All secrets share one keychain item
//! that is read once per launch, so macOS asks at most once instead of at
//! every read of every item.

use crate::error::AppError;
use std::collections::HashMap;
use std::sync::{LazyLock, Mutex};

pub const AI_API_KEY: &str = "ai-api-key";
pub const SESSION: &str = "session";
pub const CONTENT_KEY: &str = "content-key";
pub const MCP_TOKEN: &str = "mcp-token";

const VAULT_ITEM: (&str, &str) = ("mnemosyne", "vault");
/// Where each secret lived while every secret had its own keychain item.
const LEGACY_ITEMS: [(&str, (&str, &str)); 3] = [
    (AI_API_KEY, ("mnemosyne", "openai-compatible")),
    (SESSION, ("mnemosyne-sync", "session")),
    (CONTENT_KEY, ("mnemosyne-sync", "content-key-v1")),
];

trait KeyStore {
    fn read(&self, item: (&str, &str)) -> Result<Option<String>, AppError>;
    fn write(&self, item: (&str, &str), value: &str) -> Result<(), AppError>;
    fn delete(&self, item: (&str, &str)) -> Result<(), AppError>;
}

struct SystemKeychain;

impl KeyStore for SystemKeychain {
    fn read(&self, (service, account): (&str, &str)) -> Result<Option<String>, AppError> {
        match keyring::Entry::new(service, account)?.get_password() {
            Ok(value) => Ok(Some(value)),
            Err(keyring::Error::NoEntry) => Ok(None),
            Err(error) => Err(error.into()),
        }
    }

    fn write(&self, (service, account): (&str, &str), value: &str) -> Result<(), AppError> {
        keyring::Entry::new(service, account)?.set_password(value)?;
        Ok(())
    }

    fn delete(&self, (service, account): (&str, &str)) -> Result<(), AppError> {
        match keyring::Entry::new(service, account)?.delete_credential() {
            Ok(()) | Err(keyring::Error::NoEntry) => Ok(()),
            Err(error) => Err(error.into()),
        }
    }
}

enum Loaded {
    Secrets(HashMap<String, String>),
    /// A denied keychain prompt is not repeated until the next launch.
    Refused(String),
}

struct Vault<S> {
    store: S,
    loaded: Option<Loaded>,
}

impl<S: KeyStore> Vault<S> {
    const fn new(store: S) -> Self {
        Self {
            store,
            loaded: None,
        }
    }

    fn secrets(&mut self) -> Result<&mut HashMap<String, String>, AppError> {
        if self.loaded.is_none() {
            self.loaded = Some(match self.load() {
                Ok(secrets) => Loaded::Secrets(secrets),
                Err(error) => Loaded::Refused(error.to_string()),
            });
        }
        match self.loaded.as_mut() {
            Some(Loaded::Secrets(secrets)) => Ok(secrets),
            Some(Loaded::Refused(reason)) => Err(AppError::Message(reason.clone())),
            None => unreachable!("the vault was loaded above"),
        }
    }

    fn load(&self) -> Result<HashMap<String, String>, AppError> {
        if let Some(stored) = self.store.read(VAULT_ITEM)? {
            return Ok(serde_json::from_str(&stored)?);
        }
        let mut secrets = HashMap::new();
        for (name, item) in LEGACY_ITEMS {
            if let Some(value) = self.store.read(item)? {
                secrets.insert(name.to_string(), value);
            }
        }
        if !secrets.is_empty() {
            self.store
                .write(VAULT_ITEM, &serde_json::to_string(&secrets)?)?;
            for (_, item) in LEGACY_ITEMS {
                self.store.delete(item)?;
            }
        }
        Ok(secrets)
    }

    fn get(&mut self, name: &str) -> Result<Option<String>, AppError> {
        Ok(self.secrets()?.get(name).cloned())
    }

    fn set(&mut self, name: &str, value: &str) -> Result<(), AppError> {
        let mut next = self.secrets()?.clone();
        next.insert(name.to_string(), value.to_string());
        self.persist(next)
    }

    fn delete(&mut self, name: &str) -> Result<(), AppError> {
        let mut next = self.secrets()?.clone();
        if next.remove(name).is_some() {
            self.persist(next)?;
        }
        Ok(())
    }

    fn persist(&mut self, next: HashMap<String, String>) -> Result<(), AppError> {
        self.store
            .write(VAULT_ITEM, &serde_json::to_string(&next)?)?;
        self.loaded = Some(Loaded::Secrets(next));
        Ok(())
    }
}

static VAULT: LazyLock<Mutex<Vault<SystemKeychain>>> =
    LazyLock::new(|| Mutex::new(Vault::new(SystemKeychain)));

fn vault() -> Result<std::sync::MutexGuard<'static, Vault<SystemKeychain>>, AppError> {
    VAULT
        .lock()
        .map_err(|error| AppError::Message(error.to_string()))
}

pub fn get(name: &str) -> Result<Option<String>, AppError> {
    vault()?.get(name)
}

pub fn set(name: &str, value: &str) -> Result<(), AppError> {
    vault()?.set(name, value)
}

pub fn delete(name: &str) -> Result<(), AppError> {
    vault()?.delete(name)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::{Cell, RefCell};

    #[derive(Default)]
    struct FakeStore {
        items: RefCell<HashMap<(String, String), String>>,
        reads: Cell<usize>,
        refuse: Cell<bool>,
    }

    fn key((service, account): (&str, &str)) -> (String, String) {
        (service.to_string(), account.to_string())
    }

    impl KeyStore for &FakeStore {
        fn read(&self, item: (&str, &str)) -> Result<Option<String>, AppError> {
            self.reads.set(self.reads.get() + 1);
            if self.refuse.get() {
                return Err(AppError::Message("refused".into()));
            }
            Ok(self.items.borrow().get(&key(item)).cloned())
        }

        fn write(&self, item: (&str, &str), value: &str) -> Result<(), AppError> {
            self.items.borrow_mut().insert(key(item), value.to_string());
            Ok(())
        }

        fn delete(&self, item: (&str, &str)) -> Result<(), AppError> {
            self.items.borrow_mut().remove(&key(item));
            Ok(())
        }
    }

    #[test]
    fn the_keychain_is_read_once_however_often_secrets_are_used() {
        let store = FakeStore::default();
        store
            .items
            .borrow_mut()
            .insert(key(VAULT_ITEM), r#"{"session":"token"}"#.to_string());
        let mut vault = Vault::new(&store);

        for _ in 0..5 {
            assert_eq!(vault.get(SESSION).unwrap().as_deref(), Some("token"));
            assert_eq!(vault.get(AI_API_KEY).unwrap(), None);
        }

        assert_eq!(store.reads.get(), 1);
    }

    #[test]
    fn separate_legacy_items_move_into_the_vault() {
        let store = FakeStore::default();
        for (name, item) in LEGACY_ITEMS {
            store.items.borrow_mut().insert(key(item), name.to_string());
        }

        let mut vault = Vault::new(&store);
        assert_eq!(
            vault.get(CONTENT_KEY).unwrap().as_deref(),
            Some(CONTENT_KEY)
        );

        assert_eq!(store.items.borrow().len(), 1);
        assert!(store.items.borrow().contains_key(&key(VAULT_ITEM)));
        let mut restarted = Vault::new(&store);
        assert_eq!(restarted.get(SESSION).unwrap().as_deref(), Some(SESSION));
    }

    #[test]
    fn changes_survive_a_restart_and_removal_sticks() {
        let store = FakeStore::default();
        let mut vault = Vault::new(&store);
        vault.set(AI_API_KEY, "sk-test").unwrap();
        vault.set(SESSION, "token").unwrap();
        vault.delete(SESSION).unwrap();

        let mut restarted = Vault::new(&store);
        assert_eq!(
            restarted.get(AI_API_KEY).unwrap().as_deref(),
            Some("sk-test")
        );
        assert_eq!(restarted.get(SESSION).unwrap(), None);
    }

    #[test]
    fn a_denied_prompt_is_not_repeated() {
        let store = FakeStore::default();
        store.refuse.set(true);
        let mut vault = Vault::new(&store);

        assert!(vault.get(SESSION).is_err());
        assert!(vault.get(AI_API_KEY).is_err());
        assert!(vault.set(SESSION, "token").is_err());

        assert_eq!(store.reads.get(), 1);
    }
}
