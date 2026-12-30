#![allow(missing_docs)]

use std::time::{SystemTime, UNIX_EPOCH};

use laravel::foundation::ApplicationBuilder;
use laravel::http::client;
use laravel::mail::{self, Attachment, Message};
use laravel::testing::prelude::*;
use postshiba_laravel::events::{Bounced, Delivered, EventReceived};
use postshiba_laravel::{
    Error, Options, PostShibaMailer, PostShibaServiceProvider, Template, webhooks,
};
use serde_json::{Value, json};

const SECRET: &str = "hex-secret";

fn fixture(name: &str) -> Value {
    let path = format!(
        "{}/../../fixtures/catalog/{name}.json",
        env!("CARGO_MANIFEST_DIR")
    );
    serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
}

fn configure() -> ApplicationBuilder {
    Application::configure()
        .for_testing(env!("CARGO_MANIFEST_DIR"))
        .with_providers(|providers| {
            providers.add(PostShibaServiceProvider);
        })
        .with_envs([
            ("MAIL_MAILER", "postshiba"),
            ("MAIL_FROM_ADDRESS", "hello@mail.example.com"),
            ("MAIL_FROM_NAME", "Acme"),
            ("POSTSHIBA_API_KEY", "ps_test"),
            ("POSTSHIBA_WEBHOOK_SECRET", SECRET),
        ])
}

fn create() -> Application {
    configure().create()
}

fn receipt() -> Message {
    Message::new()
        .subject("Your receipt")
        .text("Thanks for your order.")
}

fn now() -> String {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_secs()
        .to_string()
}

#[laravel::test(app = create)]
async fn the_mailer_posts_the_email_to_postshiba(_app: Application) {
    let http = client::fake().prevent_stray_requests().with(
        "https://app.postshiba.com/api/v1/emails",
        fixture("email_send_response"),
    );

    let sent = mail::to("you@example.com")
        .cc("cc@example.com")
        .bcc("bcc@example.com")
        .send(
            Message::new()
                .subject("PostShiba test")
                .text("hello from PostShiba")
                .html("<p>hello from PostShiba</p>")
                .reply_to(("support@example.com", "Support"))
                .header("X-Campaign", "cmp_123")
                .header("X-Capsule-Unique-Args", r#"{"campaign_id":"cmp_123"}"#)
                .tag("site", "docs")
                .attach(Attachment::from_bytes("png-bytes", "photo.png").content_type("image/png"))
                .with(Options::new().unique_arg("order_id", 42)),
        )
        .await
        .unwrap();

    assert_eq!(sent.id(), Some("abc@capsule.test"));
    http.assert_sent_count(1);
    let request = &http.sent()[0];
    assert_eq!(request.url(), "https://app.postshiba.com/api/v1/emails");
    assert!(request.has_header("authorization", "Bearer ps_test"));
    assert_eq!(request.header("x-capsule-cluster-id"), None);
    assert_eq!(request.header("idempotency-key"), None);
    assert_eq!(
        request.data(),
        json!({
            "from": "Acme <hello@mail.example.com>",
            "to": ["you@example.com"],
            "cc": ["cc@example.com"],
            "bcc": ["bcc@example.com"],
            "reply_to": "Support <support@example.com>",
            "subject": "PostShiba test",
            "text": "hello from PostShiba",
            "html": "<p>hello from PostShiba</p>",
            "headers": { "X-Campaign": "cmp_123" },
            "unique_args": { "site": "docs", "campaign_id": "cmp_123", "order_id": 42 },
            "attachments": [
                { "filename": "photo.png", "content_type": "image/png", "content": "cG5nLWJ5dGVz" }
            ],
        })
    );
}

fn pinned() -> Application {
    configure()
        .with_envs([("POSTSHIBA_CLUSTER_ID", "NmQpXr")])
        .create()
}

#[laravel::test(app = pinned)]
async fn a_cluster_pins_the_send_without_changing_the_path(_app: Application) {
    let http = client::fake().with("*", fixture("email_send_response"));

    mail::to("you@example.com").send(receipt()).await.unwrap();

    let request = &http.sent()[0];
    assert_eq!(request.url(), "https://app.postshiba.com/api/v1/emails");
    assert!(request.has_header("x-capsule-cluster-id", "NmQpXr"));
}

fn with_team() -> Application {
    configure()
        .with_envs([
            ("POSTSHIBA_TEAM_ID", "KjkAJW"),
            ("POSTSHIBA_TENANT", "default"),
        ])
        .with_config(|config, _| {
            config
                .mail
                .add_mailer("bulk", PostShibaMailer::new().cluster("NmQpXr"));
        })
        .create()
}

#[laravel::test(app = with_team)]
async fn a_cluster_and_team_send_with_the_email_id_as_the_idempotency_key(_app: Application) {
    let http = client::fake().with("*", fixture("email_send_response"));

    mail::mailer("bulk")
        .to("you@example.com")
        .send(receipt())
        .await
        .unwrap();
    mail::mailer("bulk")
        .to("you@example.com")
        .send(
            receipt().with(
                Options::new()
                    .idempotency_key("order-1")
                    .cluster("QwErTy")
                    .tenant("acme"),
            ),
        )
        .await
        .unwrap();
    mail::to("you@example.com").send(receipt()).await.unwrap();

    let sent = http.sent();
    assert_eq!(
        sent[0].url(),
        "https://app.postshiba.com/api/v1/teams/KjkAJW/clusters/NmQpXr/sends"
    );
    assert_eq!(sent[0].header("idempotency-key").map(str::len), Some(36));
    assert_eq!(sent[0].data().get("tenant"), None);
    assert_eq!(
        sent[1].url(),
        "https://app.postshiba.com/api/v1/teams/KjkAJW/clusters/QwErTy/sends"
    );
    assert!(sent[1].has_header("idempotency-key", "order-1"));
    assert_eq!(sent[1].data()["tenant"], "acme");
    // The default mailer has no cluster, so PostShiba picks one.
    assert_eq!(sent[2].url(), "https://app.postshiba.com/api/v1/emails");
    assert_eq!(sent[2].data()["tenant"], "default");
}

#[laravel::test(app = create)]
async fn calendar_survives_the_transport(_app: Application) {
    let http = client::fake().with("*", fixture("email_send_response"));
    let calendar = fixture("email_send_request")["calendar"].clone();
    let option: postshiba_laravel::Calendar = serde_json::from_value(calendar.clone()).unwrap();
    mail::to("you@example.com")
        .send(receipt().with(option))
        .await
        .unwrap();
    assert_eq!(http.sent()[0].data()["calendar"], calendar);
}

#[laravel::test(app = create)]
async fn a_template_supplies_the_body(_app: Application) {
    let http = client::fake().with("*", fixture("email_send_template_response"));
    let template = || Template::new("welcome").variable("name", "Ada");

    mail::to("you@example.com")
        .send(Message::new().with(template()))
        .await
        .unwrap();

    assert_eq!(
        http.sent()[0].data(),
        json!({
            "from": "Acme <hello@mail.example.com>",
            "to": ["you@example.com"],
            "template": { "id": "welcome", "variables": { "name": "Ada" } },
        })
    );

    let error = mail::to("you@example.com")
        .send(receipt().with(template()))
        .await
        .unwrap_err();
    assert!(
        error.to_string().contains("can't set `html` or `text`"),
        "{error}"
    );
    http.assert_sent_count(1);
}

#[laravel::test(app = create)]
async fn a_refused_email_carries_the_api_error(_app: Application) {
    let _http = client::fake().with(
        "*",
        client::response().status(422).json(fixture("error_422")),
    );

    let error = mail::to("you@example.com")
        .send(receipt())
        .await
        .unwrap_err();

    let Some(Error::Api(api)) = error.downcast_ref::<Error>() else {
        panic!("expected an API error, got {error:?}");
    };
    assert_eq!(api.status, 422);
    assert_eq!(api.error.as_deref(), Some("invalid"));
    assert_eq!(api.field.as_deref(), Some("from"));
    assert_eq!(api.message, "From domain is not verified");
    assert!(!api.is_throttled());
    // The queue reads the response in the error's chain to decide whether to retry.
    assert!(error.chain().any(|source| {
        source
            .downcast_ref::<client::Error>()
            .and_then(client::Error::response)
            .is_some_and(|response| response.status() == 422)
    }));
}

#[laravel::test(app = create)]
async fn inline_images_fail_before_any_request(_app: Application) {
    let http = client::fake();

    let error = mail::to("you@example.com")
        .send(receipt().embed("logo", Attachment::from_bytes("png", "logo.png")))
        .await
        .unwrap_err();

    assert!(error.to_string().contains("inline images"), "{error}");
    http.assert_nothing_sent();
}

fn without_key() -> Application {
    configure().with_envs([("POSTSHIBA_API_KEY", "")]).create()
}

#[laravel::test(app = without_key)]
async fn a_missing_api_key_fails_the_send(_app: Application) {
    let http = client::fake();

    let error = mail::to("you@example.com")
        .send(receipt())
        .await
        .unwrap_err();

    assert!(error.to_string().contains("POSTSHIBA_API_KEY"), "{error}");
    http.assert_nothing_sent();
}

fn with_base_url() -> Application {
    configure()
        .with_envs([
            ("POSTSHIBA_BASE_URL", "https://postshiba.test/"),
            ("POSTSHIBA_TEAM_ID", "KjkAJW"),
        ])
        .create()
}

#[laravel::test(app = with_base_url)]
async fn the_client_calls_the_api(_app: Application) {
    let http = client::fake()
        .with("postshiba.test/api/v1/users/me", fixture("whoami"))
        .with(
            "postshiba.test/api/v1/emails/bulk",
            client::response()
                .status(202)
                .json(json!({ "id": "bLkSnD" })),
        )
        .with(
            "postshiba.test/api/v1/tenants/WbLcFd",
            client::response().status(403).json(fixture("error_403")),
        );
    let postshiba = postshiba_laravel::client().await.unwrap();

    assert_eq!(
        postshiba.get("/api/v1/users/me").await.unwrap(),
        fixture("whoami")
    );
    assert_eq!(postshiba.team_id().unwrap(), "KjkAJW");
    let bulk = postshiba
        .emails()
        .send_bulk(&json!({ "messages": [] }))
        .await
        .unwrap();
    assert_eq!(bulk["id"], "bLkSnD");
    let Err(Error::Api(api)) = postshiba.delete("api/v1/tenants/WbLcFd").await else {
        panic!("expected an API error");
    };
    assert_eq!(api.status, 403);

    let sent = http.sent();
    assert_eq!(sent[0].url(), "https://postshiba.test/api/v1/users/me");
    assert!(sent[0].has_header("authorization", "Bearer ps_test"));
    assert_eq!(sent[2].method(), "DELETE");
}

#[laravel::test(app = create)]
async fn a_signed_webhook_dispatches_its_events(app: Application) {
    let events = laravel::event::fake();
    let body = r#"[{"event":"bounce","email":"you@example.com","timestamp":1790000000,"sg_event_id":"capsule-44","smtp-id":"<abc@capsule.test>","type":"blocked","site":"docs","unique_args":{"site":"docs"}}]"#;
    let timestamp = now();

    app.post("/postshiba/webhook")
        .header("X-Capsule-Timestamp", &timestamp)
        .header(
            "X-Capsule-Signature",
            webhooks::sign(SECRET, &timestamp, body.as_bytes()),
        )
        .body(body)
        .await
        .assert_no_content();

    events.assert_dispatched_where::<Bounced>(|event| {
        event.email.as_deref() == Some("you@example.com")
            && event.kind.as_deref() == Some("blocked")
            && event.sg_event_id.as_deref() == Some("capsule-44")
            && event.smtp_id.as_deref() == Some("<abc@capsule.test>")
            && event.unique_args["site"] == "docs"
            && event.extra["site"] == "docs"
    });
    events.assert_dispatched_where::<EventReceived>(|event| event.event == "bounce");
    events.assert_not_dispatched::<Delivered>();
}

#[laravel::test(app = create)]
async fn an_unknown_event_type_is_still_received(app: Application) {
    let events = laravel::event::fake();
    let body = r#"[{"event":"open","email":"you@example.com"}]"#;
    let timestamp = now();

    app.post("/postshiba/webhook")
        .header("X-Capsule-Timestamp", &timestamp)
        .header(
            "X-Capsule-Signature",
            webhooks::sign(SECRET, &timestamp, body.as_bytes()),
        )
        .body(body)
        .await
        .assert_no_content();

    events.assert_dispatched_times::<EventReceived>(1);
}

#[laravel::test(app = create)]
async fn a_webhook_that_fails_verification_is_rejected(app: Application) {
    let events = laravel::event::fake();
    let body = r#"[{"event":"delivered"}]"#;
    let timestamp = now();
    let signature = webhooks::sign(SECRET, &timestamp, body.as_bytes());

    // A different body than the one signed.
    app.post("/postshiba/webhook")
        .header("X-Capsule-Timestamp", &timestamp)
        .header("X-Capsule-Signature", &signature)
        .body(r#"[{"event":"bounce"}]"#)
        .await
        .assert_status(401);
    // No signature.
    app.post("/postshiba/webhook")
        .body(body)
        .await
        .assert_status(401);
    // A genuine signature from 2024, replayed.
    let old = fixture("webhook_verify");
    app.post("/postshiba/webhook")
        .header("X-Capsule-Timestamp", old["timestamp"].as_str().unwrap())
        .header("X-Capsule-Signature", old["signature"].as_str().unwrap())
        .body(old["body"].as_str().unwrap().to_owned())
        .await
        .assert_status(401);
    // A genuine signature over a body that isn't an array of events.
    app.post("/postshiba/webhook")
        .header("X-Capsule-Timestamp", &timestamp)
        .header(
            "X-Capsule-Signature",
            webhooks::sign(SECRET, &timestamp, b"{}"),
        )
        .body("{}")
        .await
        .assert_status(422);

    events.assert_nothing_dispatched();
}

#[laravel::test]
async fn the_webhook_route_needs_a_secret_and_follows_the_path() {
    let app = configure()
        .with_envs([("POSTSHIBA_WEBHOOK_SECRET", "")])
        .create();
    app.post("/postshiba/webhook")
        .body("[]")
        .await
        .assert_not_found();

    let app = configure()
        .with_envs([("POSTSHIBA_WEBHOOK_PATH", "hooks/postshiba/")])
        .create();
    let timestamp = now();
    app.post("/hooks/postshiba")
        .header("X-Capsule-Timestamp", &timestamp)
        .header(
            "X-Capsule-Signature",
            webhooks::sign(SECRET, &timestamp, b"[]"),
        )
        .body("[]")
        .await
        .assert_no_content();
}

#[test]
fn verify_signature_accepts_and_rejects_the_contract_fixture() {
    let fixture = fixture("webhook_verify");
    let field = |name: &str| fixture[name].as_str().unwrap();
    let (secret, timestamp, body, signature) = (
        field("secret"),
        field("timestamp"),
        field("body").as_bytes(),
        field("signature"),
    );

    assert!(webhooks::verify_signature(
        secret, timestamp, body, signature
    ));
    assert!(webhooks::verify_signature(
        secret,
        timestamp,
        body,
        signature.trim_start_matches("sha256=")
    ));
    assert_eq!(webhooks::sign(secret, timestamp, body), signature);
    assert!(!webhooks::verify_signature(
        "other-secret",
        timestamp,
        body,
        signature
    ));
    assert!(!webhooks::verify_signature(
        secret,
        "1710000001",
        body,
        signature
    ));
    assert!(!webhooks::verify_signature(
        secret, timestamp, b"[]", signature
    ));
    assert!(!webhooks::verify_signature(
        secret,
        timestamp,
        body,
        "sha256=zz"
    ));
    assert!(!webhooks::verify_signature(secret, timestamp, body, ""));
}
