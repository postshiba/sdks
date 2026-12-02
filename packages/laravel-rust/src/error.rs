use laravel::http::client;
use serde_json::Value;

/// A PostShiba request that didn't succeed.
///
/// In a handler that returns `laravel::Result`, `?` converts it. To read the API's answer, match
/// on [`Error::Api`]. From a failed mail send, find it inside the [`laravel::Error`]:
///
/// ```
/// fn describe(error: &laravel::Error) -> Option<String> {
///     let postshiba_laravel::Error::Api(api) = error.downcast_ref()? else {
///         return None;
///     };
///
///     Some(format!("{} {:?} {:?} {}", api.status, api.error, api.field, api.message))
/// }
/// ```
#[derive(Debug, Clone, thiserror::Error)]
#[non_exhaustive]
pub enum Error {
    /// No API key is configured.
    #[error("PostShiba needs an API key; set `POSTSHIBA_API_KEY`")]
    MissingApiKey,
    /// A team-scoped call was made without a team id.
    #[error("this PostShiba call needs a team id; set `POSTSHIBA_TEAM_ID`")]
    MissingTeamId,
    /// PostShiba answered with a status outside `2xx`.
    #[error(transparent)]
    Api(Box<ApiError>),
    /// No usable response arrived: the request timed out, the connection failed, or the body
    /// wasn't JSON.
    #[error("the request to PostShiba failed")]
    Http(#[source] client::Error),
}

impl From<ApiError> for Error {
    fn from(error: ApiError) -> Self {
        Self::Api(Box::new(error))
    }
}

/// PostShiba's `{error, field, message}` answer to a request it refused.
///
/// The HTTP response is the error's [`source`](std::error::Error::source), which is how Laravel's
/// queue tells a rejection from an outage: a queued email fails without another attempt on a 4xx
/// status other than 408, 409, or 429, and retries otherwise.
#[derive(Debug, Clone, thiserror::Error)]
#[error("PostShiba answered {status}: {message}")]
#[non_exhaustive]
pub struct ApiError {
    /// The HTTP status.
    pub status: u16,
    /// The machine-readable error, such as `domain_unverified` or `throttled`.
    pub error: Option<String>,
    /// The request field the error is about, such as `from`.
    pub field: Option<String>,
    /// The explanation.
    pub message: String,
    /// On throttled and inject errors: `true` only when nothing was sent.
    pub retryable: Option<bool>,
    #[source]
    response: client::Error,
}

impl ApiError {
    pub(crate) fn new(response: client::Response) -> Self {
        let body = response.json::<Value>().unwrap_or(Value::Null);
        let text = |key: &str| body.get(key).and_then(Value::as_str).map(str::to_owned);

        Self {
            status: response.status().as_u16(),
            error: text("error"),
            field: text("field"),
            message: text("message")
                .or_else(|| text("error"))
                .unwrap_or_else(|| response.text().into_owned()),
            retryable: body.get("retryable").and_then(Value::as_bool),
            response: client::Error::Status(Box::new(response)),
        }
    }

    /// Whether the cluster hit its hourly throttle or 24-hour cap. Sending again right away hits
    /// the same cap.
    #[must_use]
    pub fn is_throttled(&self) -> bool {
        self.status == 429 && self.error.as_deref() == Some("throttled")
    }
}
