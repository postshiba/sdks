# PostShiba

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

Rust client for the PostShiba API.

## Installation

```toml
[dependencies]
postshiba = { git = "https://github.com/postshiba/postshiba-rust" }
```

Not on crates.io yet. Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

## How It Works

Create a client with a platform application token. Calls use bearer auth against `https://app.postshiba.com`. Team-scoped methods need `team_id`. Request and response bodies are JSON.

## Send an email

```rust
use postshiba::Client;
use serde_json::json;

let client = Client::new("ps_live_...")
    .team_id("KjkAJW");

let email = client.emails().send(&json!({
    "from": "hello@mail.example.com",
    "to": ["you@example.com"],
    "subject": "PostShiba test",
    "text": "hello from PostShiba",
    "html": "<p>hello from PostShiba</p>"
}))?;
```

Send a published template:

```rust
client.emails().send(&json!({
    "to": ["you@example.com"],
    "template": { "id": "welcome", "variables": { "name": "Ada" } }
}))?;
```

Pass a cluster id to pin `X-Capsule-Cluster-Id`. Omit it and the header is not sent.

```rust
client.emails().send_with(&body, "NmQpXr")?;
```

Send through a cluster with an idempotency key and sandbox mode:

```rust
client.emails().send_on_cluster(
    "NmQpXr",
    &body,
    Some("idem-123"),
    true,
)?;
```

## Send a calendar invitation

Match the UTF-8 file's `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). Use `attachments` for downloadable `.ics` files.

```rust
let ics = std::fs::read_to_string("invite.ics")?;
client.emails().send(&json!({
    "from": "hello@mail.example.com", "to": ["you@example.com"],
    "subject": "Team meeting", "text": "Join us for the team meeting.",
    "calendar": {"method": "REQUEST", "content": ics}
}))?;
```

## Send in bulk

Send up to 1,000 `messages` in one request. Each message has `to`, an optional `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values.

```rust
let batch = client.emails().send_bulk(&json!({
    "from": "Party <hello@mail.example.com>",
    "subject": "{{ name }}, you're invited",
    "html": "<p>RSVP at {{ rsvp_url }}</p>",
    "text": "RSVP at {{ rsvp_url }}",
    "reply_to": "rsvp+{{ guest_id }}@inbox.example.com",
    "headers": {
        "List-Unsubscribe": "<{{ unsubscribe_url }}>",
        "List-Unsubscribe-Post": "List-Unsubscribe=One-Click"
    },
    "unique_args": { "event_id": "evt_1" },
    "reference": "invites-2026-11-28",
    "messages": [{
        "to": "ada@example.com",
        "name": "Ada",
        "variables": {
            "guest_id": "g1",
            "rsvp_url": "https://example.com/r/g1",
            "unsubscribe_url": "https://example.com/u/g1"
        },
        "unique_args": { "invite_id": "inv_1" }
    }]
}))?;

client.emails().send_bulk_with(&body, "NmQpXr")?;
client.emails().list_bulk(Some("invites-2026-11-28"))?;
client.emails().get_bulk("bLkSnD")?;
```

Bulk sends take no idempotency key. Set `reference`, and if a request times out, check `list_bulk` for that reference before you retry.

## API

```rust
let me = client.users().me()?;
```

```rust
let clusters = client.clusters().list()?;
let cluster = client.clusters().get("NmQpXr")?;
client.clusters().create(&json!({"cluster": {"name": "edge", "size": "small", "region": "manual", "plan": "nano"}}))?;
client.clusters().update("NmQpXr", &json!({"cluster": {"plan": "small"}}))?;
client.clusters().suspend("NmQpXr")?;
client.clusters().resume("NmQpXr")?;
client.clusters().delete("NmQpXr")?;
client.clusters().boost("NmQpXr", &json!({"sku": "small_to_large"}))?;
client.clusters().extend_boost("NmQpXr", &json!({"idempotency_key": "extend-1"}))?;
client.clusters().cancel_boost("NmQpXr")?;
client.clusters().reactivate("NmQpXr")?;
client.clusters().set_auto_boost("NmQpXr", &json!({"sku": "small_to_medium", "monthly_limit": 3}))?;
```

```rust
client.network().list()?;
client.network().create(&json!({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"}))?;
client.network().assign(&json!({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"}))?;
client.network().unassign(&json!({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"}))?;
client.network().switch(&json!({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"}))?;
client.network().release(&json!({"ip_address_id": "IpQwEr"}))?;
client.network().warmup(&json!({"ip_address_id": "IpQwEr", "warmup_mode": "slow"}))?;
```

```rust
let pools = client.ip_pools().list(Some("bulk"))?;
let pool = client.ip_pools().get("PoOlIp")?;
client.ip_pools().create(&json!({"name": "site_123", "classification": "bulk", "warmup_overflow": true}))?;
client.ip_pools().update("PoOlIp", &json!({"name": "site_123_bulk", "warmup_overflow": false}))?;
client.ip_pools().add_ip("PoOlIp", &json!({"ip_address_id": "IpQwEr", "weight": 100}))?;
client.ip_pools().remove_ip("PoOlIp", &json!({"ip_address_id": "IpQwEr"}))?;
client.ip_pools().attach("PoOlIp", &json!({"cluster_id": "NmQpXr"}))?;
client.ip_pools().detach("PoOlIp", &json!({"cluster_id": "NmQpXr"}))?;
client.ip_pools().delete("PoOlIp")?;
```

```rust
let domains = client.sending_domains().list()?;
let domain = client.sending_domains().get("HsVtYk")?;
client.sending_domains().create(&json!({"sending_domain": {"name": "mail.example.com", "tenant_id": "WbLcFd"}}))?;
client.sending_domains().update("HsVtYk", &json!({"sending_domain": {"dkim_selector": "s1", "dkim_manual": true}}))?;
client.sending_domains().refresh("HsVtYk")?;
client.sending_domains().verify("HsVtYk")?;
client.sending_domains().suspend("HsVtYk")?;
client.sending_domains().resume("HsVtYk")?;
client.sending_domains().make_primary("HsVtYk")?;
client.sending_domains().delete("HsVtYk")?;
client.sending_domains().flush_queue("HsVtYk")?;
client.sending_domains().move_to("HsVtYk", &json!({"sending_domain": {"tenant_id": "WbLcFd"}}))?;
let started = client.sending_domains().can_i_send_this("HsVtYk")?;
let report = client.sending_domains().can_i_send_this_result("HsVtYk", "tok_cist")?;
```

```rust
let tenants = client.tenants().list()?;
let tenant = client.tenants().get("WbLcFd")?;
client.tenants().create(&json!({"tenant": {"name": "Acme Florist"}}))?;
client.tenants().delete("WbLcFd")?;
client.tenants().update("WbLcFd", &json!({"tenant": {"suppress_hard_bounces": false}}))?;
client.tenants().suspend("WbLcFd")?;
client.tenants().resume("WbLcFd")?;
```

```rust
let inboxes = client.inboxes().list()?;
let inbox = client.inboxes().get("PqRzMn")?;
client.inboxes().create(&json!({"inbox": {"name": "agent", "webhook_url": "https://hooks.example.com/mail", "host": "inbound.example.com", "forward_to": "you@example.com"}}))?;
client.inboxes().verify("PqRzMn")?;
client.inboxes().delete("PqRzMn")?;
client.inboxes().update("PqRzMn", &json!({"inbox": {"webhook_url": "https://hooks.example.com/mail", "webhook_format": "json"}}))?;
```

```rust
let messages = client.messages().list("PqRzMn")?;
let message = client.messages().get("PqRzMn", "GxTyVu")?;
let bytes = client.messages().download_attachment("PqRzMn", "GxTyVu", 1)?;
```

Outbound messages. Query fields left as `None` are not sent.

```rust
use postshiba::OutboundMessageListQuery;

let sent = client.outbound_messages().list(&OutboundMessageListQuery {
    q: Some("receipt".into()),
    limit: Some(50),
    ..Default::default()
})?;
let message = client.outbound_messages().get("OuTbMs")?;
let rfc822: String = client.outbound_messages().raw("OuTbMs")?;
let bytes = client.outbound_messages().download_attachment("OuTbMs", 1)?;
client.outbound_retention().get()?;
client.outbound_retention().update(&json!({"team": {"outbound_retention_days": 45}}))?;
client.dkim_signing().get()?;
client.dkim_signing().update(&json!({"team": {"sign_with_primary_domain": false}}))?;
```

```rust
use postshiba::AnalyticsQuery;

let recipient = client.recipients().get("dest@example.com")?;
let status = client.status().get()?;
let analytics = client.analytics().get(&AnalyticsQuery {
    since: Some("2026-09-15T12:00:00Z".into()),
    dimension: Some("mx_provider".into()),
    compare: Some(true),
    ..Default::default()
})?;
```

```rust
client.planned_sends().list()?;
client.planned_sends().get("PlAnSd")?;
client.planned_sends().create(&json!({"planned_send": {"cluster_id": "NmQpXr", "volume_per_hour": 500, "scheduled_for": "2026-09-21T09:00:00Z", "name": "Launch"}}))?;
client.planned_sends().cancel("PlAnSd")?;
```

```rust
client.support_tickets().list(Some(true))?;
client.support_tickets().get("SuPtKt")?;
client.support_tickets().create(&json!({"support_ticket": {"subject": "Forwarded mail bounces with SPF fail", "category": "receiving", "body": "..."}}))?;
client.support_tickets().reply("SuPtKt", &json!({"support_ticket_message": {"body": "It still bounces."}}))?;

```rust
let events = client.events().list_team()?;
let events = client.events().list("NmQpXr")?;
let event = client.events().get("JkLmNp")?;
```

```rust
let cred = client.smtp_credentials().create("NmQpXr", &json!({"smtp_credential": {"tenant_id": "WbLcFd"}}))?;
client.smtp_credentials().delete("NmQpXr", "RvWsXq")?;
client.smtp_credentials().enable("NmQpXr", "RvWsXq")?;
```

```rust
let hooks = client.webhooks().list()?;
let hook = client.webhooks().get("CdFgHj")?;
client.webhooks().create(&json!({"webhook_endpoint": {"url": "https://hooks.example.com/capsule"}}))?;
client.webhooks().update("CdFgHj", &json!({"webhook_endpoint": {"enabled": false, "event_types": ["delivered", "bounce"]}}))?;
client.webhooks().delete("CdFgHj")?;
client.webhooks().send_test("CdFgHj")?;
```

```rust
client.templates().list()?;
client.templates().get("welcome")?;
client.templates().create(&json!({"email_template": {"name": "Welcome", "alias": "welcome", "subject": "Hi {{ name }}", "html": "<p>Hi {{ name }}</p>"}}))?;
client.templates().update("TpLmQr", &json!({"email_template": {"subject": "Welcome, {{ name }}"}}))?;
client.templates().publish("TpLmQr")?;
client.templates().duplicate("TpLmQr")?;
client.templates().delete("TpLmQr")?;
```

```rust
let suppressions = client.suppressions().list()?;
client.suppressions().create(&json!({"suppression": {"email": "blocked@example.com", "tenant_id": "WbLcFd"}}))?;
client.suppressions().import(&json!({"emails": ["blocked@example.com", "old@example.com"], "tenant_id": "WbLcFd"}))?;
client.suppressions().delete("YtReWq")?;
client.suppressions().bulk_delete(&json!({"emails": ["blocked@example.com"], "reason": "bounce", "tenant_id": "WbLcFd"}))?;
```

```rust
let firewall = client.firewall().get()?;
client.firewall().update(&json!({"firewall": {"enabled_checks": ["temp_providers", "plus_addressing"]}}))?;
client.firewall().add_entry(&json!({"firewall_entry": {"list": "deny", "value": "mailinator.com"}}))?;
client.firewall().delete_entry("BnMkLo")?;
```

```rust
client.shield_sites().list()?;
client.shield_sites().get("ShLdSt")?;
client.shield_sites().create(&json!({"shield_site": {"name": "Signup", "allowed_hostnames": "acme.com, app.acme.com", "block_hosting": true}}))?;
client.shield_sites().update("ShLdSt", &json!({"shield_site": {"block_free_email": true}}))?;
client.shield_sites().rotate_secret("ShLdSt")?;
client.shield_sites().delete("ShLdSt")?;
```

## Verify webhooks

```rust
let ok = postshiba::webhooks::verify(
    secret,
    timestamp,
    raw_body,
    signature,
);
```

`verify` checks HMAC-SHA256 of `{timestamp}.{rawBody}` against `X-Capsule-Signature` after stripping a `sha256=` prefix.

## Errors and throttling

Non-2xx responses return `Error` with `error`, `field`, and `message` from the API body.

```rust
match client.clusters().create(&body) {
    Ok(cluster) => println!("{}", cluster["id"]),
    Err(err) => eprintln!("{} {} {}", err.error.unwrap_or_default(), err.field.unwrap_or_default(), err.message),
}
```

A `429` response with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour. The client does not delay for you. In a queued worker, check `err.error.as_deref() == Some("throttled")` before sending again.

Team-scoped methods return an error if `team_id` is missing.

## Contributing

```sh
cargo test
```
