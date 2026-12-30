use laravel::mail::TransportOption;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

/// PostShiba options for one email, added with [`Message::with`](laravel::mail::Message::with).
///
/// ```
/// use laravel::mail::Message;
/// use postshiba_laravel::Options;
///
/// let message = Message::new()
///     .subject("Your order has shipped")
///     .text("It's on its way.")
///     .with(
///         Options::new()
///             .unique_arg("order_id", "ord_123")
///             .cluster("NmQpXr"),
///     );
/// ```
///
/// The options are stored with the email, so they survive the queue. Other transports ignore
/// them. A message holds one `Options`: adding it again replaces the earlier one.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[non_exhaustive]
pub struct Options {
    /// Unique args, which come back on every delivery webhook event for the email.
    #[serde(default, skip_serializing_if = "Map::is_empty")]
    pub unique_args: Map<String, Value>,
    /// The cluster to send through, in place of the mailer's cluster.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cluster_id: Option<String>,
    /// The tenant to send as, in place of the mailer's tenant.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tenant: Option<String>,
    /// The idempotency key, in place of the email's ID. Used when the email is sent on a cluster
    /// with a team id configured.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub idempotency_key: Option<String>,
}

impl Options {
    /// No options.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Adds a unique arg, replacing any with the same key.
    #[must_use]
    pub fn unique_arg(mut self, key: impl Into<String>, value: impl Into<Value>) -> Self {
        self.unique_args.insert(key.into(), value.into());
        self
    }

    /// Sends through this cluster, in place of the mailer's cluster.
    #[must_use]
    pub fn cluster(mut self, cluster_id: impl Into<String>) -> Self {
        self.cluster_id = Some(cluster_id.into());
        self
    }

    /// Sends as this tenant, in place of the mailer's tenant.
    #[must_use]
    pub fn tenant(mut self, tenant: impl Into<String>) -> Self {
        self.tenant = Some(tenant.into());
        self
    }

    /// Sends this idempotency key, in place of the email's ID.
    #[must_use]
    pub fn idempotency_key(mut self, key: impl Into<String>) -> Self {
        self.idempotency_key = Some(key.into());
        self
    }
}

impl TransportOption for Options {
    const NAME: &'static str = "postshiba.options";
}

/// A published PostShiba template that supplies the email's body, with its variables.
///
/// ```
/// use laravel::mail::Message;
/// use postshiba_laravel::Template;
///
/// let message = Message::new().with(Template::new("welcome").variable("name", "Ada"));
/// ```
///
/// If the message also sets an HTML or text body, the send fails.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Template {
    id: String,
    #[serde(default, skip_serializing_if = "Map::is_empty")]
    variables: Map<String, Value>,
}

impl Template {
    /// Use the template with this alias or public id.
    pub fn new(id: impl Into<String>) -> Self {
        Self {
            id: id.into(),
            variables: Map::new(),
        }
    }

    /// Sets a template variable.
    #[must_use]
    pub fn variable(mut self, key: impl Into<String>, value: impl Into<Value>) -> Self {
        self.variables.insert(key.into(), value.into());
        self
    }
}

impl TransportOption for Template {
    const NAME: &'static str = "postshiba.template";
}

/// An iCalendar body sent alongside the message's text and HTML.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Calendar {
    /// REQUEST, CANCEL or REPLY, matching the METHOD in the calendar.
    pub method: String,
    /// UTF-8 iCalendar text.
    pub content: String,
}

impl TransportOption for Calendar {
    const NAME: &'static str = "postshiba.calendar";
}
