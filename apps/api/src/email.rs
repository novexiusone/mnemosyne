use crate::{
    config::{Config, SmtpSecurity},
    error::ApiError,
};
use async_trait::async_trait;
use lettre::{
    message::{header::ContentType, Mailbox},
    transport::smtp::authentication::Credentials,
    AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor,
};

#[async_trait]
pub trait EmailSender: Send + Sync {
    async fn send(&self, to: &str, subject: &str, body: &str) -> Result<(), ApiError>;
}

pub struct SmtpEmail {
    transport: AsyncSmtpTransport<Tokio1Executor>,
    from: Mailbox,
}

impl SmtpEmail {
    pub fn new(config: &Config) -> Result<Self, ApiError> {
        let builder = match config.smtp_security {
            SmtpSecurity::Tls => AsyncSmtpTransport::<Tokio1Executor>::relay(&config.smtp_host),
            SmtpSecurity::StartTls => {
                AsyncSmtpTransport::<Tokio1Executor>::starttls_relay(&config.smtp_host)
            }
            SmtpSecurity::None => Ok(AsyncSmtpTransport::<Tokio1Executor>::builder_dangerous(
                &config.smtp_host,
            )),
        }
        .map_err(ApiError::internal)?;
        let transport = builder
            .port(config.smtp_port)
            .credentials(Credentials::new(
                config.smtp_username.clone(),
                config.smtp_password.clone(),
            ))
            .build();
        let from = format!("{} <{}>", config.smtp_from_name, config.smtp_from_email)
            .parse()
            .map_err(|_| {
                ApiError::new(
                    axum::http::StatusCode::INTERNAL_SERVER_ERROR,
                    "EMAIL_CONFIG_ERROR",
                    "Invalid SMTP sender configuration",
                )
            })?;
        Ok(Self { transport, from })
    }
}

#[async_trait]
impl EmailSender for SmtpEmail {
    async fn send(&self, to: &str, subject: &str, body: &str) -> Result<(), ApiError> {
        let recipient = to
            .parse()
            .map_err(|_| ApiError::validation("Invalid recipient email"))?;
        let message = Message::builder()
            .from(self.from.clone())
            .to(recipient)
            .subject(subject)
            .header(ContentType::TEXT_PLAIN)
            .body(body.to_string())
            .map_err(ApiError::internal)?;
        self.transport
            .send(message)
            .await
            .map_err(ApiError::internal)?;
        Ok(())
    }
}

pub struct NoopEmail;

#[async_trait]
impl EmailSender for NoopEmail {
    async fn send(&self, _to: &str, _subject: &str, _body: &str) -> Result<(), ApiError> {
        Ok(())
    }
}
