use std::fmt;
use std::sync::LazyLock;
use std::time::Duration;

use laravel::http::Method;
use laravel::http::client::{Client, PendingRequest, reqwest};
use serde_json::Value;

use crate::{ApiError, Error, PostShibaConfig};

/// Follows no redirects, so the API key only ever reaches PostShiba, and never retries on its
/// own, so a queued email's tries are the only ones.
static HTTP: LazyLock<Client> = LazyLock::new(|| {
    Client::new()
        .user_agent(concat!(
            "postshiba-laravel-rust/",
            env!("CARGO_PKG_VERSION")
        ))
        .configure_transport(|transport| {
            transport
                .redirect(reqwest::redirect::Policy::none())
                .retry(reqwest::retry::never())
        })
});

/// A PostShiba API client that sends its requests with Laravel's HTTP client.
///
/// The service provider registers one as a singleton. Inject it in a handler:
///
/// ```
/// use laravel::container::Inject;
/// use postshiba_laravel::PostShiba;
/// use serde_json::json;
///
/// async fn send_receipt(postshiba: Inject<PostShiba>) -> laravel::Result<String> {
///     let sent = postshiba
///         .emails()
///         .send(&json!({
///             "from": "hello@mail.example.com",
///             "to": ["you@example.com"],
///             "template": { "id": "receipt", "variables": { "total": "$25.00" } },
///         }))
///         .await?;
///
///     Ok(sent["message_id"].as_str().unwrap_or_default().to_owned())
/// }
/// ```
///
/// [`get`](Self::get), [`post`](Self::post), [`patch`](Self::patch), and
/// [`delete`](Self::delete) reach the rest of the
/// [API](https://app.postshiba.com/docs/api-reference/introduction). Those calls need a Full
/// access key.
#[derive(Clone)]
pub struct PostShiba {
    api_key: Option<String>,
    team_id: Option<String>,
    base_url: String,
    timeout: Duration,
}

impl PostShiba {
    /// A client for this config, without contacting PostShiba.
    #[must_use]
    pub fn new(config: &PostShibaConfig) -> Self {
        Self {
            api_key: config.api_key.clone(),
            team_id: config.team_id.clone(),
            base_url: config.base_url.trim_end_matches('/').to_owned(),
            timeout: config.timeout,
        }
    }

    /// Sends email.
    #[must_use]
    pub fn emails(&self) -> Emails<'_> {
        Emails { client: self }
    }

    /// The configured team id, for building team-scoped paths.
    ///
    /// # Errors
    ///
    /// Fails when `POSTSHIBA_TEAM_ID` isn't set.
    pub fn team_id(&self) -> Result<&str, Error> {
        self.team_id.as_deref().ok_or(Error::MissingTeamId)
    }

    /// `GET` a path such as `/api/v1/users/me`, and return the JSON body.
    ///
    /// # Errors
    ///
    /// Fails when the request fails or PostShiba answers outside `2xx`.
    pub async fn get(&self, path: &str) -> Result<Value, Error> {
        self.send(self.request(Method::GET, path)?).await
    }

    /// `POST` a JSON body to a path, and return the JSON body of the answer.
    ///
    /// # Errors
    ///
    /// Fails when the request fails or PostShiba answers outside `2xx`.
    pub async fn post(&self, path: &str, body: &Value) -> Result<Value, Error> {
        self.send(self.request(Method::POST, path)?.json(body))
            .await
    }

    /// `PATCH` a JSON body to a path, and return the JSON body of the answer.
    ///
    /// # Errors
    ///
    /// Fails when the request fails or PostShiba answers outside `2xx`.
    pub async fn patch(&self, path: &str, body: &Value) -> Result<Value, Error> {
        self.send(self.request(Method::PATCH, path)?.json(body))
            .await
    }

    /// `DELETE` a path, and return the JSON body of the answer.
    ///
    /// # Errors
    ///
    /// Fails when the request fails or PostShiba answers outside `2xx`.
    pub async fn delete(&self, path: &str) -> Result<Value, Error> {
        self.send(self.request(Method::DELETE, path)?).await
    }

    fn request(&self, method: Method, path: &str) -> Result<PendingRequest, Error> {
        let api_key = self.api_key.as_deref().ok_or(Error::MissingApiKey)?;

        Ok(HTTP
            .request(
                method,
                format!("{}/{}", self.base_url, path.trim_start_matches('/')),
            )
            .token(api_key)
            .accept_json()
            .timeout(self.timeout))
    }

    async fn send(&self, request: PendingRequest) -> Result<Value, Error> {
        let response = request.send().await.map_err(Error::Http)?;
        if !response.successful() {
            return Err(ApiError::new(response).into());
        }
        if response.bytes().is_empty() {
            return Ok(Value::Null);
        }

        response.json().map_err(Error::Http)
    }
}

impl fmt::Debug for PostShiba {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("PostShiba")
            .field("api_key", &self.api_key.as_ref().map(|_| "[redacted]"))
            .field("team_id", &self.team_id)
            .field("base_url", &self.base_url)
            .field("timeout", &self.timeout)
            .finish()
    }
}

/// The send endpoints. Each body is the API's
/// [send request](https://app.postshiba.com/docs/api-reference/introduction).
#[derive(Debug, Clone, Copy)]
pub struct Emails<'a> {
    client: &'a PostShiba,
}

impl Emails<'_> {
    /// Sends one email with `POST /api/v1/emails`. PostShiba picks the cluster.
    ///
    /// # Errors
    ///
    /// Fails when the request fails or PostShiba refuses the email.
    pub async fn send(&self, body: &Value) -> Result<Value, Error> {
        self.client.post("/api/v1/emails", body).await
    }

    /// Sends one email with `POST /api/v1/emails` through the cluster with this id.
    ///
    /// # Errors
    ///
    /// Fails when the request fails or PostShiba refuses the email.
    pub async fn send_with(&self, body: &Value, cluster_id: &str) -> Result<Value, Error> {
        let request = self
            .client
            .request(Method::POST, "/api/v1/emails")?
            .header("X-Capsule-Cluster-Id", cluster_id)
            .json(body);

        self.client.send(request).await
    }

    /// Sends one email on a cluster with an idempotency key, so a retry with the same key and
    /// body is never sent twice. Needs the team id.
    ///
    /// # Errors
    ///
    /// Fails when the team id isn't set, the request fails, or PostShiba refuses the email.
    pub async fn send_on_cluster(
        &self,
        cluster_id: &str,
        body: &Value,
        idempotency_key: &str,
    ) -> Result<Value, Error> {
        let path = format!(
            "/api/v1/teams/{}/clusters/{cluster_id}/sends",
            self.client.team_id()?
        );
        let request = self
            .client
            .request(Method::POST, &path)?
            .header("Idempotency-Key", idempotency_key)
            .json(body);

        self.client.send(request).await
    }

    /// Sends up to 1,000 personalized messages with `POST /api/v1/emails/bulk`.
    ///
    /// Bulk sends take no idempotency key. Set `reference`, and check
    /// `GET /api/v1/emails/bulk?reference=...` before retrying a request that timed out.
    ///
    /// # Errors
    ///
    /// Fails when the request fails or PostShiba refuses the batch.
    pub async fn send_bulk(&self, body: &Value) -> Result<Value, Error> {
        self.client.post("/api/v1/emails/bulk", body).await
    }
}
