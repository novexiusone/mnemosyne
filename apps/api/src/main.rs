use mnemosyne_api::{
    app::build_app_with_email,
    config::{load_dotenv, Config},
    db,
    email::SmtpEmail,
    maintenance,
};
use std::sync::Arc;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    load_dotenv()?;
    let config = Config::from_env()?;
    tracing_subscriber::fmt()
        .with_env_filter(tracing_subscriber::EnvFilter::new(&config.rust_log))
        .init();
    let email = Arc::new(SmtpEmail::new(&config)?);
    let pool = db::connect(&config.database_url, config.database_busy_timeout).await?;
    maintenance::spawn(pool.clone());
    let address = format!("{}:{}", config.host, config.port);
    let listener = tokio::net::TcpListener::bind(&address).await?;
    tracing::info!(%address, "API listening");
    axum::serve(
        listener,
        build_app_with_email(pool, config, email)
            .into_make_service_with_connect_info::<std::net::SocketAddr>(),
    )
    .await?;
    Ok(())
}
