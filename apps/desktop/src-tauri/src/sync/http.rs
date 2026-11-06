use std::sync::LazyLock;
use std::time::Duration;

/// An unreachable server must fail fast: the system default would keep a sync
/// or a sign-out waiting for over a minute.
const CONNECT_TIMEOUT: Duration = Duration::from_secs(5);
const REQUEST_TIMEOUT: Duration = Duration::from_secs(60);

static CLIENT: LazyLock<reqwest::Client> = LazyLock::new(|| {
    reqwest::Client::builder()
        .connect_timeout(CONNECT_TIMEOUT)
        .timeout(REQUEST_TIMEOUT)
        .build()
        .expect("the HTTP client configuration is valid")
});

/// The HTTP client for every call to the Sync API.
pub fn client() -> reqwest::Client {
    CLIENT.clone()
}
