//! The webhook endpoint: verifies each delivery and dispatches its [events](crate::events).
//!
//! When `POSTSHIBA_WEBHOOK_SECRET` is set, the service provider registers [`handle`] at
//! `POST /postshiba/webhook`, or at `POSTSHIBA_WEBHOOK_PATH`.
//!
//! PostShiba signs every webhook with `X-Capsule-Timestamp` and `X-Capsule-Signature`, which is
//! `sha256=` plus the hex HMAC-SHA256 of `{timestamp}.{body}`. Inbox webhooks use the same
//! headers with the inbox's own secret. Check those in a handler of your own with
//! [`verify_signature`].

use std::time::{Duration, SystemTime, UNIX_EPOCH};

use hmac::{Hmac, KeyInit, Mac};
use laravel::axum::body::Bytes;
use laravel::axum::http::{HeaderMap, StatusCode};
use sha2::Sha256;

use crate::PostShibaConfig;
use crate::events::DeliveryEvent;

/// Verifies a delivery and dispatches its [events](crate::events).
///
/// Answers `204` once the listeners have run, and `401` when the signature is missing, wrong, or
/// too old. A listener's error answers `500`, so PostShiba delivers the webhook again later.
///
/// # Errors
///
/// Fails when the signing secret isn't configured, or a listener fails.
pub async fn handle(headers: HeaderMap, body: Bytes) -> laravel::Result<StatusCode> {
    let events = match verify(&headers, &body) {
        Ok(events) => events,
        Err(Rejected::MissingSecret) => {
            return Err(laravel::Error::new(500, Rejected::MissingSecret));
        }
        Err(Rejected::Body(_)) => return Ok(StatusCode::UNPROCESSABLE_ENTITY),
        Err(_) => return Ok(StatusCode::UNAUTHORIZED),
    };

    crate::events::dispatch(events).await?;

    Ok(StatusCode::NO_CONTENT)
}

/// Verifies a delivery webhook with the configured secret and tolerance, and returns its events.
///
/// Pass the raw body exactly as it arrived.
///
/// # Errors
///
/// Fails when the secret isn't configured, the signature doesn't match, the timestamp is outside
/// the tolerance, or the body isn't an array of events.
pub fn verify(headers: &HeaderMap, body: &[u8]) -> Result<Vec<DeliveryEvent>, Rejected> {
    let config = laravel::config();
    let webhooks = &config.section::<PostShibaConfig>().webhooks;
    let secret = webhooks.secret.as_deref().ok_or(Rejected::MissingSecret)?;
    let header = |name: &str| headers.get(name).and_then(|value| value.to_str().ok());
    let timestamp = header("X-Capsule-Timestamp").ok_or(Rejected::MissingHeader)?;
    let signature = header("X-Capsule-Signature").ok_or(Rejected::MissingHeader)?;

    if !verify_signature(secret, timestamp, body, signature) {
        return Err(Rejected::Signature);
    }
    if !fresh(timestamp, webhooks.tolerance) {
        return Err(Rejected::Timestamp);
    }

    Ok(serde_json::from_slice(body)?)
}

/// Whether `signature` is the HMAC-SHA256 of `{timestamp}.{body}` keyed with `secret`, compared
/// in constant time. A `sha256=` prefix on the signature is ignored.
///
/// This checks the signature only. Reject old timestamps yourself to guard against replays.
#[must_use]
pub fn verify_signature(secret: &str, timestamp: &str, body: &[u8], signature: &str) -> bool {
    let signature = signature.strip_prefix("sha256=").unwrap_or(signature);
    let Some(signature) = decode_hex(signature) else {
        return false;
    };

    mac(secret, timestamp, body)
        .verify_slice(&signature)
        .is_ok()
}

/// The `X-Capsule-Signature` value for a body: `sha256=` plus the hex HMAC-SHA256 of
/// `{timestamp}.{body}`. Use it to sign requests in your application's tests.
#[must_use]
pub fn sign(secret: &str, timestamp: &str, body: &[u8]) -> String {
    let digest = mac(secret, timestamp, body).finalize().into_bytes();
    let mut signature = String::from("sha256=");
    for byte in digest {
        signature.push_str(&format!("{byte:02x}"));
    }

    signature
}

fn mac(secret: &str, timestamp: &str, body: &[u8]) -> Hmac<Sha256> {
    let mut mac = Hmac::<Sha256>::new_from_slice(secret.as_bytes())
        .expect("HMAC accepts a key of any length");
    mac.update(timestamp.as_bytes());
    mac.update(b".");
    mac.update(body);

    mac
}

fn decode_hex(input: &str) -> Option<Vec<u8>> {
    if !input.len().is_multiple_of(2) {
        return None;
    }

    input
        .as_bytes()
        .chunks(2)
        .map(|pair| u8::from_str_radix(std::str::from_utf8(pair).ok()?, 16).ok())
        .collect()
}

/// Whether the signed Unix timestamp is within `tolerance` of now.
fn fresh(timestamp: &str, tolerance: Duration) -> bool {
    let Ok(signed) = timestamp.parse::<u64>() else {
        return false;
    };
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |elapsed| elapsed.as_secs());

    now.abs_diff(signed) <= tolerance.as_secs()
}

/// Why [`verify`] rejected a delivery.
#[derive(Debug, thiserror::Error)]
#[non_exhaustive]
pub enum Rejected {
    /// The endpoint has no signing secret.
    #[error(
        "the PostShiba webhook endpoint needs a signing secret; set `POSTSHIBA_WEBHOOK_SECRET`"
    )]
    MissingSecret,
    /// `X-Capsule-Timestamp` or `X-Capsule-Signature` is missing.
    #[error("the webhook is missing its timestamp or signature header")]
    MissingHeader,
    /// The signature doesn't match the body.
    #[error("the webhook's signature doesn't match")]
    Signature,
    /// The signed timestamp is outside the tolerance.
    #[error("the webhook's timestamp is outside the tolerance")]
    Timestamp,
    /// The signature matches, but the body isn't an array of events.
    #[error("the webhook's body isn't an array of events")]
    Body(#[from] serde_json::Error),
}
