use super::Server;
use crate::db::{Db, DEFAULT_PERMISSIONS};
use crate::models::{McpConfig, McpPermission};
use serde_json::{json, Value};
use std::net::TcpListener;
use std::sync::Mutex;
use tauri::Manager;

const TOKEN: &str = "test-token";

fn free_port() -> u16 {
    TcpListener::bind(("127.0.0.1", 0))
        .unwrap()
        .local_addr()
        .unwrap()
        .port()
}

struct Client {
    http: reqwest::Client,
    url: String,
    session: Option<String>,
}

impl Client {
    fn new(port: u16) -> Self {
        Self {
            http: reqwest::Client::new(),
            url: format!("http://127.0.0.1:{port}/mcp"),
            session: None,
        }
    }

    async fn post(&mut self, token: Option<&str>, body: Value) -> reqwest::Response {
        let mut request = self
            .http
            .post(&self.url)
            .header("Accept", "application/json, text/event-stream")
            .json(&body);
        if let Some(token) = token {
            request = request.bearer_auth(token);
        }
        if let Some(session) = &self.session {
            request = request.header("mcp-session-id", session);
        }
        request.send().await.unwrap()
    }

    /// Replies arrive as server-sent events; the JSON is on the `data:` line.
    async fn call(&mut self, id: u32, method: &str, params: Value) -> Value {
        let body = json!({"jsonrpc": "2.0", "id": id, "method": method, "params": params});
        let response = self.post(Some(TOKEN), body).await;
        if let Some(session) = response.headers().get("mcp-session-id") {
            self.session = Some(session.to_str().unwrap().into());
        }
        let text = response.text().await.unwrap();
        let data = text
            .lines()
            .filter_map(|line| line.strip_prefix("data:"))
            .map(str::trim)
            .find(|data| !data.is_empty())
            .unwrap_or(text.trim());
        serde_json::from_str(data).unwrap_or(Value::Null)
    }

    async fn initialize(&mut self) {
        let params = json!({"protocolVersion": "2025-03-26", "capabilities": {}, "clientInfo": {"name": "test", "version": "1"}});
        self.call(1, "initialize", params).await;
        let notice = json!({"jsonrpc": "2.0", "method": "notifications/initialized"});
        self.post(Some(TOKEN), notice).await;
    }

    async fn tool_names(&mut self, id: u32) -> Vec<String> {
        let tools = self.call(id, "tools/list", json!({})).await;
        tools["result"]["tools"]
            .as_array()
            .unwrap()
            .iter()
            .map(|tool| tool["name"].as_str().unwrap().into())
            .collect()
    }

    async fn tool(&mut self, id: u32, name: &str, arguments: Value) -> Value {
        let reply = self
            .call(
                id,
                "tools/call",
                json!({"name": name, "arguments": arguments}),
            )
            .await;
        let text = reply["result"]["content"][0]["text"]
            .as_str()
            .unwrap_or("null");
        serde_json::from_str(text).unwrap_or(Value::Null)
    }
}

const EVERYTHING: [McpPermission; 13] = [
    McpPermission::ReadDecks,
    McpPermission::CreateDecks,
    McpPermission::UpdateDecks,
    McpPermission::DeleteDecks,
    McpPermission::ReadFolders,
    McpPermission::CreateFolders,
    McpPermission::UpdateFolders,
    McpPermission::DeleteFolders,
    McpPermission::ReadCards,
    McpPermission::CreateCards,
    McpPermission::UpdateCards,
    McpPermission::DeleteCards,
    McpPermission::ReadStatistics,
];

async fn running(
    permissions: &[McpPermission],
) -> (
    tauri::App<tauri::test::MockRuntime>,
    Server,
    u16,
    tempfile::TempDir,
) {
    let dir = tempfile::tempdir().unwrap();
    let db = Db::new(dir.path().join("test.db"), dir.path().join("media")).unwrap();
    let app = tauri::test::mock_app();
    app.manage(Mutex::new(db));
    let port = free_port();
    let server = Server::default();
    let config = McpConfig {
        enabled: true,
        port,
        permissions: permissions.to_vec(),
    };
    server
        .apply(app.handle(), &config, || Ok(TOKEN.into()))
        .await
        .unwrap();
    (app, server, port, dir)
}

#[tokio::test]
async fn rejects_requests_without_the_token() {
    let (_app, _server, port, _dir) = running(&EVERYTHING).await;
    let mut client = Client::new(port);
    let body = json!({"jsonrpc": "2.0", "id": 1, "method": "tools/list"});
    assert_eq!(client.post(None, body.clone()).await.status(), 401);
    assert_eq!(client.post(Some("wrong"), body).await.status(), 401);
}

#[tokio::test]
async fn manages_decks_and_notes_and_hides_deleting_by_default() {
    let (_app, _server, port, _dir) = running(&DEFAULT_PERMISSIONS).await;
    let mut client = Client::new(port);
    client.initialize().await;

    let names = client.tool_names(2).await;
    assert!(names.contains(&"create_deck".to_string()));
    assert!(!names.iter().any(|name| name.starts_with("delete_")));

    let deck = client
        .tool(3, "create_deck", json!({"name": "Biology"}))
        .await;
    let deck_id = deck["id"].as_str().unwrap();
    let note = json!({"deck_id": deck_id, "kind": "basic", "front": "Cell", "back": "Unit of life", "tags": ""});
    let created = client
        .tool(4, "create_notes", json!({"notes": [note]}))
        .await;
    assert_eq!(created["created"], 1);
    let listed = client.tool(5, "list_notes", json!({"query": "cell"})).await;
    assert_eq!(listed.as_array().unwrap().len(), 1);
}

#[tokio::test]
async fn deletes_when_allowed_and_stops_listening_when_disabled() {
    let (app, server, port, _dir) = running(&EVERYTHING).await;
    let mut client = Client::new(port);
    client.initialize().await;
    let deck = client.tool(2, "create_deck", json!({"name": "Temp"})).await;
    client
        .tool(3, "delete_deck", json!({"id": deck["id"]}))
        .await;
    assert!(client
        .tool(4, "list_decks", json!({}))
        .await
        .as_array()
        .unwrap()
        .is_empty());

    let off = McpConfig {
        enabled: false,
        port,
        permissions: EVERYTHING.to_vec(),
    };
    server
        .apply(app.handle(), &off, || Ok(TOKEN.into()))
        .await
        .unwrap();
    assert!(client.http.get(&client.url).send().await.is_err());
}

#[tokio::test]
async fn offers_only_the_tools_that_are_allowed() {
    let allowed = [McpPermission::ReadDecks, McpPermission::CreateCards];
    let (_app, _server, port, _dir) = running(&allowed).await;
    let mut client = Client::new(port);
    client.initialize().await;

    let mut names = client.tool_names(2).await;
    names.sort();
    assert_eq!(names, ["create_notes", "list_decks"]);
    let denied = client
        .call(
            3,
            "tools/call",
            json!({"name": "create_deck", "arguments": {"name": "No"}}),
        )
        .await;
    assert!(denied["error"].is_object());
}

/// A tool missing from the permission table would stay listed here.
#[tokio::test]
async fn offers_nothing_without_permissions() {
    let (_app, _server, port, _dir) = running(&[]).await;
    let mut client = Client::new(port);
    client.initialize().await;
    assert!(client.tool_names(2).await.is_empty());
}

#[test]
fn remembers_the_permissions_and_leaves_deleting_off_until_chosen() {
    let dir = tempfile::tempdir().unwrap();
    let db = Db::new(dir.path().join("test.db"), dir.path().join("media")).unwrap();
    assert_eq!(db.mcp_config().unwrap().permissions, DEFAULT_PERMISSIONS);

    let config = McpConfig {
        permissions: vec![McpPermission::DeleteCards],
        ..db.mcp_config().unwrap()
    };
    db.set_mcp_config(&config).unwrap();
    assert_eq!(db.mcp_config().unwrap().permissions, config.permissions);
}
