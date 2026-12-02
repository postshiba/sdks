//! The events the webhook endpoint dispatches.
//!
//! PostShiba posts each delivery event as a one-item array in the SendGrid Event Webhook format.
//! For each verified event, the endpoint dispatches the typed event, such as [`Delivered`], and
//! then [`EventReceived`], so one listener can see every event:
//!
//! ```
//! use laravel::event::Event;
//! use postshiba_laravel::events::{Bounced, EventReceived};
//!
//! async fn disable_recipient(event: Event<Bounced>) -> laravel::Result<()> {
//!     if event.kind.as_deref() == Some("bounce") {
//!         // A hard bounce: stop sending to `event.email`.
//!     }
//!     Ok(())
//! }
//!
//! async fn log_event(event: Event<EventReceived>) {
//!     println!("{} {:?}", event.event, event.email);
//! }
//! ```
//!
//! A delivery that PostShiba retries carries the same `sg_event_id`. Use it to drop duplicates.

use std::ops::Deref;

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

/// One delivery event, as PostShiba posts it. Fields with no value are left out.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[non_exhaustive]
pub struct DeliveryEvent {
    /// The event type, such as `delivered` or `bounce`.
    pub event: String,
    /// The recipient's address.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub email: Option<String>,
    /// Unix time the event happened.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub timestamp: Option<i64>,
    /// The unique event id. A retried delivery carries the same id.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sg_event_id: Option<String>,
    /// The PostShiba message id, which the send returned.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sg_message_id: Option<String>,
    /// The message's `Message-ID` header.
    #[serde(default, rename = "smtp-id", skip_serializing_if = "Option::is_none")]
    pub smtp_id: Option<String>,
    /// The receiving server's SMTP reply.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub response: Option<String>,
    /// On `deferred`, `bounce`, and `dropped`: why delivery failed.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
    /// The enhanced status code, such as `5.1.1`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub status: Option<String>,
    /// On `deferred`, `bounce`, and `dropped`: the failure category.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bounce_classification: Option<String>,
    /// On `bounce`: `bounce` for a hard bounce, `blocked` otherwise.
    #[serde(default, rename = "type", skip_serializing_if = "Option::is_none")]
    pub kind: Option<String>,
    /// The slug of the PostShiba tenant that sent the message.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tenant_id: Option<String>,
    /// The unique args set at send time.
    #[serde(default, skip_serializing_if = "Map::is_empty")]
    pub unique_args: Map<String, Value>,
    /// `true` on the sample event that "Send test" posts.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub test: bool,
    /// Every other field, such as `from`, `subject`, `attempt`, and the copied unique args.
    #[serde(flatten)]
    pub extra: Map<String, Value>,
}

macro_rules! delivery_events {
    ($($(#[$doc:meta])* $name:ident => $event:literal,)+) => {
        $(
            $(#[$doc])*
            #[derive(Debug, Clone, PartialEq)]
            pub struct $name(pub DeliveryEvent);

            impl Deref for $name {
                type Target = DeliveryEvent;

                fn deref(&self) -> &DeliveryEvent {
                    &self.0
                }
            }
        )+

        /// Dispatches the typed event for the event's type, if this version knows the type.
        async fn dispatch_typed(event: &DeliveryEvent) -> laravel::Result<()> {
            match event.event.as_str() {
                $($event => laravel::event::dispatch($name(event.clone())).await,)+
                _ => Ok(()),
            }
        }
    };
}

delivery_events! {
    /// `processed`: PostShiba accepted the message for delivery.
    Processed => "processed",
    /// `delivered`: the receiving server accepted the message.
    Delivered => "delivered",
    /// `deferred`: the receiving server asked PostShiba to try again later. Delivery continues.
    Deferred => "deferred",
    /// `bounce`: the message was not delivered. `kind` is `bounce` for a bad address and
    /// `blocked` when the message was refused.
    Bounced => "bounce",
    /// `dropped`: PostShiba did not send the message to this recipient. `reason` says why, such
    /// as `suppressed`.
    Dropped => "dropped",
    /// `spamreport`: the recipient marked the message as spam.
    SpamReported => "spamreport",
    /// `unsubscribe`: the recipient unsubscribed with the List-Unsubscribe link.
    Unsubscribed => "unsubscribe",
}

/// Any verified delivery event, dispatched after its typed event. An event whose type this
/// version doesn't know is dispatched only as this.
#[derive(Debug, Clone, PartialEq)]
pub struct EventReceived(pub DeliveryEvent);

impl Deref for EventReceived {
    type Target = DeliveryEvent;

    fn deref(&self) -> &DeliveryEvent {
        &self.0
    }
}

/// Dispatches the events for verified delivery events: for each, its typed event, then
/// [`EventReceived`].
///
/// # Errors
///
/// Returns the first listener's error.
pub async fn dispatch(events: Vec<DeliveryEvent>) -> laravel::Result<()> {
    for event in events {
        dispatch_typed(&event).await?;
        laravel::event::dispatch(EventReceived(event)).await?;
    }

    Ok(())
}
