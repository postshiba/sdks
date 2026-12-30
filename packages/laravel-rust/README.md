# PostShiba for Laravel for Rust

[![crates.io](https://img.shields.io/crates/v/postshiba-laravel.svg)](https://crates.io/crates/postshiba-laravel)
[![docs.rs](https://img.shields.io/docsrs/postshiba-laravel)](https://docs.rs/postshiba-laravel)
[![license](https://img.shields.io/crates/l/postshiba-laravel.svg)](https://github.com/postshiba/postshiba-laravel-rust/blob/main/LICENSE)

Send email from [Laravel for Rust](https://crates.io/crates/laravel-rust) through [PostShiba](https://postshiba.com). The crate adds a `postshiba` mail driver, a PostShiba API client, and a webhook endpoint that turns delivery events into Laravel events.

## Installation

```sh
cargo add postshiba-laravel
```

Needs Rust 1.99 or later and `laravel-rust` 0.1.4 or later.

Add the service provider in `src/app.rs`:

```rust,no_run
use std::process::ExitCode;

use laravel::Application;
use postshiba_laravel::PostShibaServiceProvider;

fn main() -> ExitCode {
    Application::configure()
        .with_providers(|providers| {
            providers.add(PostShibaServiceProvider);
        })
        .run()
}
```

Set the mailer and your API key in `.env`:

```ini
MAIL_MAILER=postshiba
MAIL_FROM_ADDRESS=hello@mail.example.com
POSTSHIBA_API_KEY=YOUR_API_KEY
```

Use a Send only key from [Create an API key](https://app.postshiba.com/docs/create-an-api-key). The from address must be on a [verified domain](https://app.postshiba.com/docs/add-a-domain).

## How It Works

The provider adds a mailer named `postshiba`. Laravel renders the email, and the driver posts it to `POST /api/v1/emails` with your key as a bearer token. `send`, `queue`, and `send_background` all use it.

Requests go through Laravel's HTTP client, so its hooks and tracing see them and `laravel::http::client::fake()` fakes them in tests. The client follows no redirects, so the key only reaches PostShiba.

## Send an email

```rust
use laravel::mail::{self, Message};

async fn send_receipt() -> laravel::Result<()> {
    mail::to("you@example.com")
        .send(
            Message::new()
                .subject("Your receipt")
                .html("<p>Thanks for your order.</p>")
                .text("Thanks for your order."),
        )
        .await?;

    Ok(())
}
```

Mailables, mail views, `cc`, `bcc`, `reply_to`, custom headers, and attachments work as usual. Attachments are sent base64-encoded, up to 10 files and 18 MB in total. Inline images (`embed`) fail the send, because the API has no inline attachments yet.

### Send a calendar invitation

Pass UTF-8 iCalendar text in `ics`. Match its `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). The transport option travels with the queued message.

```rust
use laravel::mail::{self, Message};
use postshiba_laravel::Calendar;

async fn send_invitation(ics: String) -> laravel::Result<()> {
    let calendar = Calendar { method: "REQUEST".into(), content: ics };
    mail::to("you@example.com")
        .send(Message::new().subject("Team meeting").text("Join us.").with(calendar))
        .await?;
    Ok(())
}
```

### Unique args

Unique args come back on every delivery webhook event for the email. Laravel tags are sent as unique args, and `Options` adds values of any JSON type:

```rust
use laravel::mail::Message;
use postshiba_laravel::Options;

fn shipped(order_id: u64) -> Message {
    Message::new()
        .subject("Your order has shipped")
        .text("It's on its way.")
        .tag("campaign", "shipping")
        .with(Options::new().unique_arg("order_id", order_id))
}
```

An `X-Capsule-Unique-Args` header holding a JSON object works too, as in the other PostShiba mail adapters.

### Templates

Send a published PostShiba template instead of a body. Leave out `html` and `text`:

```rust
use laravel::mail::Message;
use postshiba_laravel::Template;

fn welcome(name: &str) -> Message {
    Message::new().with(Template::new("welcome").variable("name", name))
}
```

### Clusters and safe retries

Without a cluster, PostShiba picks your first cluster that is ready to send. Pin one in `.env`:

```ini
POSTSHIBA_CLUSTER_ID=NmQpXr
POSTSHIBA_TEAM_ID=KjkAJW
```

With both set, the driver sends on that cluster with the email's ID as an `Idempotency-Key`. The ID stays the same across a queued email's retries, so a retry after a timeout is never sent twice. With only a cluster id, the email still goes through that cluster, without a key. The team id is on the **API keys** page.

Add mailers of your own to send through several clusters or tenants:

```rust
use laravel::Application;
use laravel::foundation::ApplicationBuilder;
use postshiba_laravel::{PostShibaMailer, PostShibaServiceProvider};

fn configure() -> ApplicationBuilder {
    Application::configure()
        .with_providers(|providers| {
            providers.add(PostShibaServiceProvider);
        })
        .with_config(|config, _| {
            config.mail.add_mailer("transactional", PostShibaMailer::new().cluster("NmQpXr"));
            config.mail.add_mailer("marketing", PostShibaMailer::new().cluster("QwErTy").tenant("news"));
        })
}
```

Then send with `mail::mailer("marketing").to(..)`. `Options::new().cluster(..)` and `.tenant(..)` override the mailer for one email.

## API

The provider registers a `PostShiba` client. Inject it in a handler, or call `postshiba_laravel::client()` elsewhere:

```rust
use laravel::container::Inject;
use postshiba_laravel::PostShiba;
use serde_json::json;

async fn invite(postshiba: Inject<PostShiba>) -> laravel::Result<String> {
    let batch = postshiba
        .emails()
        .send_bulk(&json!({
            "from": "Party <hello@mail.example.com>",
            "subject": "{{ name }}, you're invited",
            "text": "RSVP at {{ rsvp_url }}",
            "reference": "invites-2026-12-02",
            "messages": [
                { "to": "ada@example.com", "name": "Ada", "variables": { "rsvp_url": "https://example.com/r/g1" } }
            ]
        }))
        .await?;

    Ok(batch["id"].as_str().unwrap_or_default().to_owned())
}
```

`emails()` has `send`, `send_with` (pin a cluster), `send_on_cluster` (idempotency key), and `send_bulk`. `get`, `post`, `patch`, and `delete` reach every other endpoint in the [API reference](https://app.postshiba.com/docs/api-reference/introduction) and return the JSON body:

```rust
async fn domains() -> laravel::Result<serde_json::Value> {
    let postshiba = postshiba_laravel::client().await?;
    let path = format!("/api/v1/teams/{}/sending_domains", postshiba.team_id()?);

    Ok(postshiba.get(&path).await?)
}
```

Calls other than sending need a Full access key. Keep that key out of your deployed app when sending is all it does.

## Verify webhooks

Set the signing secret of your [webhook endpoint](https://app.postshiba.com/docs/webhooks/introduction), and the provider registers `POST /postshiba/webhook`:

```ini
POSTSHIBA_WEBHOOK_SECRET=YOUR_SIGNING_SECRET
```

Each request is checked against `X-Capsule-Signature` and `X-Capsule-Timestamp` before the body is parsed. A wrong or missing signature, or a timestamp more than 5 minutes old, gets `401`. Each verified event is dispatched as a Laravel event:

```rust
use laravel::Application;
use laravel::event::Event;
use laravel::foundation::ApplicationBuilder;
use postshiba_laravel::events::{Bounced, EventReceived};

async fn stop_sending(event: Event<Bounced>) -> laravel::Result<()> {
    if event.kind.as_deref() == Some("bounce") {
        // A hard bounce. Stop sending to `event.email`.
    }

    Ok(())
}

async fn log_event(event: Event<EventReceived>) {
    println!("{} {:?} {:?}", event.event, event.email, event.unique_args.get("order_id"));
}

fn configure() -> ApplicationBuilder {
    Application::configure().with_events(|events, _| {
        events.listen(stop_sending);
        events.listen(log_event);
    })
}
```

| Event | `event` | When |
| --- | --- | --- |
| `Processed` | `processed` | PostShiba accepted the message |
| `Delivered` | `delivered` | The receiving server accepted it |
| `Deferred` | `deferred` | The receiving server asked to retry later |
| `Bounced` | `bounce` | Not delivered. `kind` is `bounce` or `blocked` |
| `Dropped` | `dropped` | Not sent, such as to a suppressed address |
| `SpamReported` | `spamreport` | The recipient marked it as spam |
| `Unsubscribed` | `unsubscribe` | The recipient unsubscribed |
| `EventReceived` | any | Every event, after its typed event |

The endpoint answers `204` once every listener has run. A listener error answers `500`, and PostShiba delivers the event again later with the same `sg_event_id`, so use that id to drop duplicates.

| Variable | Default |
| --- | --- |
| `POSTSHIBA_WEBHOOK_PATH` | `/postshiba/webhook` |
| `POSTSHIBA_WEBHOOK_TOLERANCE` | `300` seconds |

Inbox webhooks use the same headers with the inbox's own secret. Check those in a route of your own with `postshiba_laravel::webhooks::verify_signature(secret, timestamp, body, signature)`. `webhooks::sign` builds a signature for your tests.

## Errors and throttling

A failed send returns a `laravel::Error` that holds a `postshiba_laravel::Error`. Its `Api` variant carries the API's `error`, `field`, and `message`:

```rust
use postshiba_laravel::Error;

fn describe(error: &laravel::Error) -> Option<String> {
    let Error::Api(api) = error.downcast_ref::<Error>()? else {
        return None;
    };

    Some(format!("{} {:?} {:?} {}", api.status, api.error, api.field, api.message))
}
```

A queued email that PostShiba refuses with a 4xx status other than 408, 409, or 429 fails without another attempt, because sending it again gets the same answer. Other failures are retried by the queue.

A `429` with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately: retries inside the same hour hit the same cap. The driver does not delay for you. Check `api.is_throttled()` and release the job until the next hour.

A `502` with `error` `inject_timeout_unknown` means the email may have been queued. Set `POSTSHIBA_CLUSTER_ID` and `POSTSHIBA_TEAM_ID` so a retry carries the same idempotency key and can't send it twice.

## Configuration

| Variable | Default | Purpose |
| --- | --- | --- |
| `POSTSHIBA_API_KEY` | | API key. Needed to send |
| `POSTSHIBA_CLUSTER_ID` | | Cluster the `postshiba` mailer sends through |
| `POSTSHIBA_TEAM_ID` | | Team id, for idempotent sends and team-scoped API calls |
| `POSTSHIBA_TENANT` | | Tenant the `postshiba` mailer sends as |
| `POSTSHIBA_TIMEOUT` | `30` | Seconds one request may take |
| `POSTSHIBA_BASE_URL` | `https://app.postshiba.com` | API base URL |
| `POSTSHIBA_WEBHOOK_SECRET` | | Signing secret. Registers the webhook endpoint |

Change any of it in code with `config.section_mut::<PostShibaConfig>()` in `with_config`.

## Testing your application

Fake PostShiba like any other HTTP request:

```rust
use laravel::http::client;
use laravel::mail::{self, Message};
use serde_json::json;

async fn sends_the_receipt() {
    let http = client::fake()
        .prevent_stray_requests()
        .with("https://app.postshiba.com/api/v1/emails", json!({ "queued": true, "message_id": "abc@capsule.test" }));

    mail::to("you@example.com")
        .send(Message::new().subject("Your receipt").text("Thanks."))
        .await
        .unwrap();

    http.assert_sent(|request| request.data()["subject"] == "Your receipt");
}
```

Put that body in a `#[laravel::test]`. Use `laravel::mail::fake()` when the test doesn't need to see the request.

## Contributing

Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks). This repository is a one-way mirror of `packages/laravel-rust`.

```sh
cargo test
```
