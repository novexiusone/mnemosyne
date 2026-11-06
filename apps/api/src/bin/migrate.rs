use mnemosyne_api::{
    config::{load_dotenv, Config},
    db,
};

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    load_dotenv()?;
    let config = Config::from_env()?;
    let pool = db::connect(&config.database_url, config.database_busy_timeout).await?;
    pool.close().await;
    Ok(())
}
