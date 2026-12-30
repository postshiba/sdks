use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use laravel::mail::{Address, Email, SentMessage, Transport};
use serde_json::{Map, Value, json};

use crate::{Error, Options, PostShiba, PostShibaConfig, PostShibaMailer, Template};

/// The header whose JSON object value is sent as unique args, as in the other PostShiba mail
/// adapters.
const UNIQUE_ARGS_HEADER: &str = "X-Capsule-Unique-Args";

/// Sends Laravel email through the PostShiba API.
///
/// The service provider registers it as the `postshiba` mail driver, so applications rarely
/// create one themselves.
///
/// With a cluster and a team id configured, each email is sent with its ID as the idempotency
/// key. The ID stays the same across a queued email's retries, so a retry after a timeout doesn't
/// send the email twice. Without them, the email goes to `POST /api/v1/emails`, which takes no
/// idempotency key.
#[derive(Debug)]
pub struct PostShibaTransport {
    client: PostShiba,
    idempotent: bool,
    mailer: PostShibaMailer,
}

impl PostShibaTransport {
    /// A transport for one mailer, without contacting PostShiba.
    ///
    /// # Errors
    ///
    /// Fails when the config has no API key.
    pub fn new(config: &PostShibaConfig, mailer: PostShibaMailer) -> Result<Self, Error> {
        if config.api_key.is_none() {
            return Err(Error::MissingApiKey);
        }

        Ok(Self {
            client: PostShiba::new(config),
            idempotent: config.team_id.is_some(),
            mailer,
        })
    }
}

impl Transport for PostShibaTransport {
    async fn send(&self, email: &Email) -> laravel::Result<SentMessage> {
        let options = email.option::<Options>()?.unwrap_or_default();
        let cluster = options
            .cluster_id
            .clone()
            .or_else(|| self.mailer.cluster_id.clone());
        let key = options.idempotency_key.clone();
        let body = payload(email, options, self.mailer.tenant.as_deref()).await?;

        let emails = self.client.emails();
        let sent = match cluster.as_deref() {
            Some(cluster) if self.idempotent => {
                let key = key.as_deref().unwrap_or_else(|| email.id());
                emails.send_on_cluster(cluster, &body, key).await
            }
            Some(cluster) => emails.send_with(&body, cluster).await,
            None => emails.send(&body).await,
        }
        .map_err(|error| laravel::Error::new(500, error))?;

        Ok(sent
            .get("message_id")
            .and_then(Value::as_str)
            .map(SentMessage::new)
            .unwrap_or_default())
    }
}

/// The API's send request for an email.
async fn payload(email: &Email, options: Options, tenant: Option<&str>) -> laravel::Result<Value> {
    let list = |addresses: &[Address]| {
        addresses
            .iter()
            .map(ToString::to_string)
            .collect::<Vec<_>>()
    };
    let mut body = Map::new();

    body.insert("from".into(), email.from().to_string().into());
    body.insert("to".into(), list(email.to()).into());
    if !email.cc().is_empty() {
        body.insert("cc".into(), list(email.cc()).into());
    }
    if !email.bcc().is_empty() {
        body.insert("bcc".into(), list(email.bcc()).into());
    }
    if !email.reply_to().is_empty() {
        body.insert("reply_to".into(), list(email.reply_to()).join(", ").into());
    }
    if !email.subject().is_empty() {
        body.insert("subject".into(), email.subject().into());
    }
    if let Some(html) = email.html() {
        body.insert("html".into(), html.into());
    }
    if let Some(text) = email.text() {
        body.insert("text".into(), text.into());
    }

    // Tags first, then the header, then the options: the more specific source wins a key.
    let mut unique_args: Map<String, Value> = email
        .tags()
        .iter()
        .map(|(name, value)| (name.clone(), value.clone().into()))
        .collect();
    let mut headers = Map::new();
    for (name, value) in email.headers() {
        if name.eq_ignore_ascii_case(UNIQUE_ARGS_HEADER) {
            let Ok(Value::Object(args)) = serde_json::from_str(value) else {
                return Err(laravel::Error::msg(format!(
                    "the `{UNIQUE_ARGS_HEADER}` header must hold a JSON object"
                )));
            };
            unique_args.extend(args);
        } else {
            headers.insert(name.clone(), value.clone().into());
        }
    }
    unique_args.extend(options.unique_args);
    if !headers.is_empty() {
        body.insert("headers".into(), headers.into());
    }
    if !unique_args.is_empty() {
        body.insert("unique_args".into(), unique_args.into());
    }
    if let Some(tenant) = options.tenant.as_deref().or(tenant) {
        body.insert("tenant".into(), tenant.into());
    }

    let mut attachments = Vec::with_capacity(email.attachments().len());
    for attachment in email.attachments() {
        if attachment.content_id().is_some() {
            return Err(laravel::Error::msg(format!(
                "PostShiba doesn't send inline images yet; attach `{}` or link to it instead",
                attachment.file_name()
            )));
        }
        // Laravel has already read every attachment except URL attachments, which it downloads
        // here.
        attachments.push(json!({
            "filename": attachment.file_name(),
            "content_type": attachment.mime_type(),
            "content": STANDARD.encode(attachment.bytes().await?),
        }));
    }
    if !attachments.is_empty() {
        body.insert("attachments".into(), attachments.into());
    }

    if let Some(calendar) = email.option::<crate::Calendar>()? {
        body.insert("calendar".into(), json!(calendar));
    }
    if let Some(template) = email.option::<Template>()? {
        if email.html().is_some() || email.text().is_some() {
            return Err(laravel::Error::msg(
                "a PostShiba template supplies the email's body, so the message can't set `html` or `text`",
            ));
        }
        body.insert("template".into(), serde_json::to_value(template)?);
    }

    Ok(body.into())
}
