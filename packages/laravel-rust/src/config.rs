use std::fmt;
use std::time::Duration;

use laravel::config::Env;
use laravel::config::mail::MailerConfig;

/// The name of the mail driver, and of the mailer the service provider adds.
pub const DRIVER: &str = "postshiba";

/// The PostShiba API's base URL.
pub const DEFAULT_BASE_URL: &str = "https://app.postshiba.com";

/// The PostShiba config section: the API key, where to send, and the webhook endpoint.
///
/// The [service provider](crate::PostShibaServiceProvider) reads it from the environment:
///
/// | Field | Variable | Default |
/// | --- | --- | --- |
/// | `api_key` | `POSTSHIBA_API_KEY` | None |
/// | `team_id` | `POSTSHIBA_TEAM_ID` | None |
/// | `base_url` | `POSTSHIBA_BASE_URL` | `https://app.postshiba.com` |
/// | `timeout` | `POSTSHIBA_TIMEOUT`, in seconds | 30 seconds |
/// | `webhooks` | See [`WebhookConfig`] | |
///
/// To change it in code, edit the section in the application's config callback:
///
/// ```
/// use std::time::Duration;
///
/// use laravel::Application;
/// use postshiba_laravel::{PostShibaConfig, PostShibaServiceProvider};
///
/// Application::configure()
///     .with_providers(|providers| {
///         providers.add(PostShibaServiceProvider);
///     })
///     .with_config(|config, _| {
///         config.section_mut::<PostShibaConfig>().timeout = Duration::from_secs(10);
///     });
/// ```
#[derive(Clone)]
#[non_exhaustive]
pub struct PostShibaConfig {
    /// The API key. A Send only key is enough for the mail driver.
    pub api_key: Option<String>,
    /// The team id, for team-scoped API calls and for sends with an idempotency key.
    pub team_id: Option<String>,
    /// The API's base URL, without a trailing path.
    pub base_url: String,
    /// How long one API request may take, including reading the response.
    pub timeout: Duration,
    /// The webhook endpoint.
    pub webhooks: WebhookConfig,
}

impl Default for PostShibaConfig {
    fn default() -> Self {
        Self {
            api_key: None,
            team_id: None,
            base_url: DEFAULT_BASE_URL.to_owned(),
            timeout: Duration::from_secs(30),
            webhooks: WebhookConfig::default(),
        }
    }
}

impl PostShibaConfig {
    /// Reads the section from the environment, starting from its defaults. Empty values count
    /// as not set.
    #[must_use]
    pub fn from_env(env: &Env) -> Self {
        let defaults = Self::default();
        Self {
            api_key: value(env, "POSTSHIBA_API_KEY"),
            team_id: value(env, "POSTSHIBA_TEAM_ID"),
            base_url: value(env, "POSTSHIBA_BASE_URL").unwrap_or(defaults.base_url),
            timeout: env
                .get::<f64>("POSTSHIBA_TIMEOUT")
                .and_then(|seconds| Duration::try_from_secs_f64(seconds).ok())
                .unwrap_or(defaults.timeout),
            webhooks: WebhookConfig::from_env(env),
        }
    }
}

impl fmt::Debug for PostShibaConfig {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("PostShibaConfig")
            .field("api_key", &self.api_key.as_ref().map(|_| "[redacted]"))
            .field("team_id", &self.team_id)
            .field("base_url", &self.base_url)
            .field("timeout", &self.timeout)
            .field("webhooks", &self.webhooks)
            .finish()
    }
}

/// The webhook endpoint's settings.
///
/// | Field | Variable | Default |
/// | --- | --- | --- |
/// | `secret` | `POSTSHIBA_WEBHOOK_SECRET` | None |
/// | `path` | `POSTSHIBA_WEBHOOK_PATH` | `/postshiba/webhook` |
/// | `tolerance` | `POSTSHIBA_WEBHOOK_TOLERANCE`, in seconds | 300 seconds |
///
/// The service provider registers the endpoint only when `secret` is set.
#[derive(Clone)]
#[non_exhaustive]
pub struct WebhookConfig {
    /// The webhook endpoint's signing secret.
    pub secret: Option<String>,
    /// The path the service provider registers the endpoint at.
    pub path: String,
    /// How far the signed timestamp may be from the current time.
    pub tolerance: Duration,
}

impl Default for WebhookConfig {
    fn default() -> Self {
        Self {
            secret: None,
            path: "/postshiba/webhook".to_owned(),
            tolerance: Duration::from_secs(300),
        }
    }
}

impl WebhookConfig {
    /// Reads the settings from the environment, starting from their defaults.
    #[must_use]
    pub fn from_env(env: &Env) -> Self {
        let defaults = Self::default();
        Self {
            secret: value(env, "POSTSHIBA_WEBHOOK_SECRET"),
            path: value(env, "POSTSHIBA_WEBHOOK_PATH")
                .map(|path| format!("/{}", path.trim_matches('/')))
                .unwrap_or(defaults.path),
            tolerance: env
                .get::<u64>("POSTSHIBA_WEBHOOK_TOLERANCE")
                .map_or(defaults.tolerance, Duration::from_secs),
        }
    }
}

impl fmt::Debug for WebhookConfig {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("WebhookConfig")
            .field("secret", &self.secret.as_ref().map(|_| "[redacted]"))
            .field("path", &self.path)
            .field("tolerance", &self.tolerance)
            .finish()
    }
}

/// The settings of one mailer that sends through PostShiba.
///
/// Each mailer can send through its own cluster and tenant:
///
/// ```
/// use laravel::config::mail::Mail;
/// use postshiba_laravel::PostShibaMailer;
///
/// let mut mail = Mail::default();
/// mail.add_mailer("transactional", PostShibaMailer::new().cluster("NmQpXr"));
/// mail.add_mailer("marketing", PostShibaMailer::new().cluster("QwErTy"));
/// ```
#[derive(Debug, Clone, Default, PartialEq, Eq)]
#[non_exhaustive]
pub struct PostShibaMailer {
    /// The cluster the mailer sends through, or `None` to let PostShiba pick one.
    pub cluster_id: Option<String>,
    /// The tenant the mailer sends as, or `None` for the default tenant.
    pub tenant: Option<String>,
}

impl PostShibaMailer {
    /// A mailer that lets PostShiba pick the cluster.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Reads `POSTSHIBA_CLUSTER_ID` and `POSTSHIBA_TENANT`, for the `postshiba` mailer that the
    /// service provider adds.
    #[must_use]
    pub fn from_env(env: &Env) -> Self {
        Self {
            cluster_id: value(env, "POSTSHIBA_CLUSTER_ID"),
            tenant: value(env, "POSTSHIBA_TENANT"),
        }
    }

    /// Sends through this cluster.
    #[must_use]
    pub fn cluster(mut self, cluster_id: impl Into<String>) -> Self {
        self.cluster_id = Some(cluster_id.into());
        self
    }

    /// Sends as this tenant.
    #[must_use]
    pub fn tenant(mut self, tenant: impl Into<String>) -> Self {
        self.tenant = Some(tenant.into());
        self
    }
}

impl From<PostShibaMailer> for MailerConfig {
    fn from(mailer: PostShibaMailer) -> Self {
        MailerConfig::custom(DRIVER).settings(mailer).into()
    }
}

/// A variable's trimmed value, or `None` when it is unset or empty.
fn value(env: &Env, key: &str) -> Option<String> {
    env.get::<String>(key)
        .map(|value| value.trim().to_owned())
        .filter(|value| !value.is_empty())
}
