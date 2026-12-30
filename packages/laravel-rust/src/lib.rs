//! The [PostShiba](https://postshiba.com) mail driver for
//! [Laravel for Rust](https://docs.rs/laravel-rust): send email through PostShiba, call the
//! PostShiba API, and receive verified delivery webhooks as Laravel events.
//!
//! Add the [service provider](PostShibaServiceProvider):
//!
//! ```no_run
//! use std::process::ExitCode;
//!
//! use laravel::Application;
//! use postshiba_laravel::PostShibaServiceProvider;
//!
//! fn main() -> ExitCode {
//!     Application::configure()
//!         .with_providers(|providers| {
//!             providers.add(PostShibaServiceProvider);
//!         })
//!         .run()
//! }
//! ```
//!
//! Set `MAIL_MAILER=postshiba` and `POSTSHIBA_API_KEY`, then send email as usual:
//!
//! ```no_run
//! use laravel::mail::{self, Message};
//!
//! # async fn example() -> laravel::Result<()> {
//! mail::to("you@example.com")
//!     .send(Message::new().subject("Your receipt").text("Thanks for your order."))
//!     .await?;
//! # Ok(()) }
//! ```
//!
//! Requests go through Laravel's HTTP client, so `laravel::http::client::fake()` fakes them in
//! tests. The [README](https://github.com/postshiba/postshiba-laravel-rust#readme) is the guide.

mod client;
mod config;
mod error;
pub mod events;
mod options;
mod provider;
mod transport;
pub mod webhooks;

pub use client::{Emails, PostShiba};
pub use config::{DEFAULT_BASE_URL, DRIVER, PostShibaConfig, PostShibaMailer, WebhookConfig};
pub use error::{ApiError, Error};
pub use options::{Calendar, Options, Template};
pub use provider::{PostShibaServiceProvider, register};
pub use transport::PostShibaTransport;

/// The application's PostShiba client, which the service provider registers.
///
/// ```no_run
/// # async fn example() -> laravel::Result<()> {
/// let postshiba = postshiba_laravel::client().await?;
/// let me = postshiba.get("/api/v1/users/me").await?;
/// # let _ = me;
/// # Ok(()) }
/// ```
///
/// In a handler, inject it with `Inject<PostShiba>` instead.
///
/// # Errors
///
/// Fails when the service provider isn't registered.
pub async fn client() -> laravel::Result<laravel::container::Inject<PostShiba>> {
    laravel::container::resolve::<PostShiba>().await
}

/// Compiles the README examples as doctests.
#[cfg(doctest)]
#[doc = include_str!("../README.md")]
pub struct ReadmeDoctests;
