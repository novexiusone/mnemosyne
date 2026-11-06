use ipnet::IpNet;
use std::{fmt, time::Duration};
use url::Url;

/// Loads the file named by `ENV_FILE`, which must exist, or else the default
/// `.env` if there is one.
pub fn load_dotenv() -> Result<(), dotenvy::Error> {
    if let Ok(path) = std::env::var("ENV_FILE") {
        dotenvy::from_filename(path)?;
        return Ok(());
    }
    let _ = dotenvy::from_filename("apps/api/.env").or_else(|_| dotenvy::dotenv());
    Ok(())
}

#[derive(Clone)]
pub struct Config {
    pub database_url: String,
    pub host: String,
    pub port: u16,
    pub public_url: Url,
    pub trusted_proxy_cidrs: Vec<IpNet>,
    pub database_busy_timeout: Duration,
    pub access_token_ttl: Duration,
    pub refresh_token_ttl: Duration,
    pub email_verification_token_ttl: Duration,
    pub password_reset_token_ttl: Duration,
    pub email_verification_required: bool,
    pub smtp_host: String,
    pub smtp_port: u16,
    pub smtp_username: String,
    pub smtp_password: String,
    pub smtp_from_email: String,
    pub smtp_from_name: String,
    pub smtp_security: SmtpSecurity,
    pub request_body_limit_bytes: usize,
    pub sync_max_batch_size: usize,
    pub sync_max_ciphertext_bytes: usize,
    pub sync_default_pull_limit: u32,
    pub sync_max_pull_limit: u32,
    pub auth_rate_limit_requests: u32,
    pub auth_rate_limit_window: Duration,
    pub sync_rate_limit_requests: u32,
    pub sync_rate_limit_window: Duration,
    pub rust_log: String,
}

#[derive(Clone, Copy)]
pub enum SmtpSecurity {
    Tls,
    StartTls,
    None,
}

#[derive(Debug, thiserror::Error)]
#[error("invalid configuration: {0}")]
pub struct ConfigError(String);

impl fmt::Debug for Config {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter
            .debug_struct("Config")
            .field("database_url", &self.database_url)
            .field("host", &self.host)
            .field("port", &self.port)
            .field("public_url", &self.public_url)
            .field("smtp_host", &self.smtp_host)
            .field("smtp_password", &"[redacted]")
            .finish_non_exhaustive()
    }
}

impl Config {
    pub fn from_env() -> Result<Self, ConfigError> {
        Self::from_lookup(|key| std::env::var(key).ok())
    }

    pub fn from_lookup<F>(lookup: F) -> Result<Self, ConfigError>
    where
        F: Fn(&str) -> Option<String>,
    {
        let get = |key: &str| lookup(key).filter(|value| !value.trim().is_empty());
        let database_url = required(&get, "DATABASE_URL")?;
        let host = required(&get, "HOST")?;
        let port = parse(&get, "PORT")?;
        let public_url = Url::parse(&required(&get, "PUBLIC_URL")?)
            .map_err(|_| ConfigError("PUBLIC_URL must be an absolute URL".into()))?;
        if !matches!(public_url.scheme(), "http" | "https") {
            return Err(ConfigError("PUBLIC_URL must use http or https".into()));
        }
        let trusted_proxy_cidrs = get("TRUSTED_PROXY_CIDRS")
            .map(|value| {
                value
                    .split(',')
                    .map(str::trim)
                    .filter(|value| !value.is_empty())
                    .map(|value| {
                        value
                            .parse()
                            .map_err(|_| ConfigError(format!("invalid proxy CIDR: {value}")))
                    })
                    .collect::<Result<Vec<_>, _>>()
            })
            .transpose()?
            .unwrap_or_default();
        let sync_default_pull_limit = parse(&get, "SYNC_DEFAULT_PULL_LIMIT")?;
        let sync_max_pull_limit = parse(&get, "SYNC_MAX_PULL_LIMIT")?;
        if sync_default_pull_limit == 0 || sync_default_pull_limit > sync_max_pull_limit {
            return Err(ConfigError(
                "SYNC_DEFAULT_PULL_LIMIT must be positive and no greater than SYNC_MAX_PULL_LIMIT"
                    .into(),
            ));
        }

        Ok(Self {
            database_url,
            host,
            port,
            public_url,
            trusted_proxy_cidrs,
            database_busy_timeout: Duration::from_millis(parse(&get, "DATABASE_BUSY_TIMEOUT_MS")?),
            access_token_ttl: Duration::from_secs(parse(&get, "ACCESS_TOKEN_TTL_SECONDS")?),
            refresh_token_ttl: Duration::from_secs(parse(&get, "REFRESH_TOKEN_TTL_SECONDS")?),
            email_verification_token_ttl: Duration::from_secs(parse(
                &get,
                "EMAIL_VERIFICATION_TOKEN_TTL_SECONDS",
            )?),
            password_reset_token_ttl: Duration::from_secs(parse(
                &get,
                "PASSWORD_RESET_TOKEN_TTL_SECONDS",
            )?),
            email_verification_required: parse(&get, "EMAIL_VERIFICATION_REQUIRED")?,
            smtp_host: required(&get, "SMTP_HOST")?,
            smtp_port: parse(&get, "SMTP_PORT")?,
            smtp_username: required(&get, "SMTP_USERNAME")?,
            smtp_password: required(&get, "SMTP_PASSWORD")?,
            smtp_from_email: required(&get, "SMTP_FROM_EMAIL")?,
            smtp_from_name: required(&get, "SMTP_FROM_NAME")?,
            smtp_security: match required(&get, "SMTP_SECURITY")?.as_str() {
                "tls" => SmtpSecurity::Tls,
                "starttls" => SmtpSecurity::StartTls,
                "none" => SmtpSecurity::None,
                _ => {
                    return Err(ConfigError(
                        "SMTP_SECURITY must be tls, starttls or none".into(),
                    ))
                }
            },
            request_body_limit_bytes: parse(&get, "REQUEST_BODY_LIMIT_BYTES")?,
            sync_max_batch_size: parse(&get, "SYNC_MAX_BATCH_SIZE")?,
            sync_max_ciphertext_bytes: parse(&get, "SYNC_MAX_CIPHERTEXT_BYTES")?,
            sync_default_pull_limit,
            sync_max_pull_limit,
            auth_rate_limit_requests: parse(&get, "AUTH_RATE_LIMIT_REQUESTS")?,
            auth_rate_limit_window: Duration::from_secs(parse(
                &get,
                "AUTH_RATE_LIMIT_WINDOW_SECONDS",
            )?),
            sync_rate_limit_requests: parse(&get, "SYNC_RATE_LIMIT_REQUESTS")?,
            sync_rate_limit_window: Duration::from_secs(parse(
                &get,
                "SYNC_RATE_LIMIT_WINDOW_SECONDS",
            )?),
            rust_log: required(&get, "RUST_LOG")?,
        })
    }
}

fn required(get: &impl Fn(&str) -> Option<String>, key: &str) -> Result<String, ConfigError> {
    get(key).ok_or_else(|| ConfigError(format!("{key} is required")))
}

fn parse<T>(get: &impl Fn(&str) -> Option<String>, key: &str) -> Result<T, ConfigError>
where
    T: std::str::FromStr,
{
    required(get, key)?
        .parse()
        .map_err(|_| ConfigError(format!("{key} has an invalid value")))
}

#[cfg(test)]
mod tests {
    use super::Config;
    use std::collections::HashMap;

    #[test]
    fn missing_database_url_is_rejected() {
        let values: HashMap<&str, String> = HashMap::new();
        let error = Config::from_lookup(|key| values.get(key).cloned()).unwrap_err();
        assert!(error.to_string().contains("DATABASE_URL"));
    }

    #[test]
    fn dev_environment_is_complete_and_skips_email_verification() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/.env.dev");
        let values = dotenvy::from_filename_iter(path)
            .unwrap()
            .collect::<Result<HashMap<_, _>, _>>()
            .unwrap();
        let config = Config::from_lookup(|key| values.get(key).cloned()).unwrap();
        assert!(!config.email_verification_required);
    }

    #[test]
    fn complete_environment_is_loaded() {
        let values = HashMap::from([
            ("DATABASE_URL", "sqlite://./test.db"),
            ("HOST", "127.0.0.1"),
            ("PORT", "4100"),
            ("PUBLIC_URL", "https://api.example.com"),
            ("TRUSTED_PROXY_CIDRS", "173.245.48.0/20,103.21.244.0/22"),
            ("DATABASE_BUSY_TIMEOUT_MS", "5000"),
            ("ACCESS_TOKEN_TTL_SECONDS", "900"),
            ("REFRESH_TOKEN_TTL_SECONDS", "2592000"),
            ("EMAIL_VERIFICATION_TOKEN_TTL_SECONDS", "86400"),
            ("PASSWORD_RESET_TOKEN_TTL_SECONDS", "3600"),
            ("EMAIL_VERIFICATION_REQUIRED", "true"),
            ("SMTP_HOST", "smtp.example.com"),
            ("SMTP_PORT", "465"),
            ("SMTP_USERNAME", "mailer@example.com"),
            ("SMTP_PASSWORD", "secret"),
            ("SMTP_FROM_EMAIL", "mailer@example.com"),
            ("SMTP_FROM_NAME", "Mnemosyne"),
            ("SMTP_SECURITY", "tls"),
            ("REQUEST_BODY_LIMIT_BYTES", "1048576"),
            ("SYNC_MAX_BATCH_SIZE", "100"),
            ("SYNC_MAX_CIPHERTEXT_BYTES", "524288"),
            ("SYNC_DEFAULT_PULL_LIMIT", "100"),
            ("SYNC_MAX_PULL_LIMIT", "500"),
            ("AUTH_RATE_LIMIT_REQUESTS", "10"),
            ("AUTH_RATE_LIMIT_WINDOW_SECONDS", "60"),
            ("SYNC_RATE_LIMIT_REQUESTS", "120"),
            ("SYNC_RATE_LIMIT_WINDOW_SECONDS", "60"),
            ("RUST_LOG", "info"),
        ]);
        let config =
            Config::from_lookup(|key| values.get(key).map(|value| value.to_string())).unwrap();
        assert_eq!(config.port, 4100);
        assert_eq!(config.public_url.as_str(), "https://api.example.com/");
        assert_eq!(config.sync_max_batch_size, 100);
        assert_eq!(config.trusted_proxy_cidrs.len(), 2);
        assert!(config.email_verification_required);
    }
}
