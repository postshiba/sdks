# PostShiba

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

Dart client for the PostShiba API.

## Installation

```yaml
dependencies:
  postshiba:
    git:
      url: https://github.com/postshiba/postshiba-dart.git
```

Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

## How It Works

`PostShiba` is a thin HTTPS client. It sends `Authorization: Bearer <apiKey>` to `https://app.postshiba.com/api/v1`. Pass `teamId` for team-scoped routes. `GET /users/me` does not return a team id.

## Send an email

```dart
final client = PostShiba("ps_xxx", teamId: "KjkAJW");

await client.emails.send({
  "from": "hello@mail.example.com",
  "to": ["you@example.com"],
  "subject": "Hello",
  "html": "<p>Hi</p>",
  "text": "Hi",
});
```

Pass a cluster id to pin `X-Capsule-Cluster-Id`. Omit it and the header is not sent.

```dart
await client.emails.send({...}, clusterId: "NmQpXr");
```

Cluster send accepts `Idempotency-Key` and `sandbox`:

```dart
await client.emails.sendOnCluster(
  "NmQpXr",
  {
    "from": "hello@mail.example.com",
    "to": ["you@example.com"],
    "subject": "Hello",
    "text": "Hi",
  },
  idempotencyKey: "idem-1",
  sandbox: true,
);
```

## Send a calendar invitation

Use UTF-8 iCalendar text in `ics` and match its `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). Use `attachments` for downloadable `.ics` files.

```dart
await client.emails.send({
  "from": "hello@mail.example.com", "to": ["you@example.com"],
  "subject": "Team meeting", "text": "Join us for the team meeting.",
  "calendar": {"method": "REQUEST", "content": ics},
});
```

## Send in bulk

Send up to 1,000 `messages` in one request. Each message has `to`, an optional `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values.

```dart
await client.emails.sendBulk({
  "from": "Party <hello@mail.example.com>",
  "subject": "{{ name }}, you're invited",
  "html": "<p>RSVP at {{ rsvp_url }}</p>",
  "text": "RSVP at {{ rsvp_url }}",
  "reply_to": "rsvp+{{ guest_id }}@inbox.example.com",
  "headers": {
    "List-Unsubscribe": "<{{ unsubscribe_url }}>",
    "List-Unsubscribe-Post": "List-Unsubscribe=One-Click",
  },
  "unique_args": {"event_id": "evt_1"},
  "reference": "invites-2026-11-28",
  "messages": [
    {
      "to": "ada@example.com",
      "name": "Ada",
      "variables": {
        "guest_id": "g1",
        "rsvp_url": "https://example.com/r/g1",
        "unsubscribe_url": "https://example.com/u/g1",
      },
      "unique_args": {"invite_id": "inv_1"},
    },
  ],
});
```

`sendBulk` takes `clusterId` like `send`. It takes no idempotency key. Set `reference`, and if a request times out, check `listBulk(reference: ...)` before you retry.

## API

```dart
final client = PostShiba(
  "ps_xxx",
  baseUrl: "https://app.postshiba.com",
  teamId: "KjkAJW",
);
```

Inject `http.Client` in tests:

```dart
PostShiba("ps_xxx", teamId: "KjkAJW", httpClient: mock);
```

### Users

```dart
await client.users.me();
```

### Emails

```dart
await client.emails.send({...}, clusterId: "NmQpXr");
await client.emails.sendOnCluster("NmQpXr", {...}, sandbox: true);
await client.emails.send({
  "to": ["you@example.com"],
  "template": {"id": "welcome", "variables": {"name": "Ada"}},
});
await client.emails.sendBulk({...}, clusterId: "NmQpXr");
await client.emails.listBulk(reference: "invites-2026-11-28");
await client.emails.getBulk("bLkSnD");
```

### Clusters

```dart
await client.clusters.list();
await client.clusters.get("NmQpXr");
await client.clusters.create({
  "cluster": {"name": "edge", "size": "small", "region": "manual", "plan": "nano"},
});
await client.clusters.update("NmQpXr", {
  "cluster": {"plan": "small"},
});
await client.clusters.suspend("NmQpXr");
await client.clusters.resume("NmQpXr");
await client.clusters.delete("NmQpXr");
await client.clusters.boost("NmQpXr", {"sku": "small_to_large"});
await client.clusters.extendBoost("NmQpXr", {"idempotency_key": "extend-1"});
await client.clusters.cancelBoost("NmQpXr");
await client.clusters.reactivate("NmQpXr");
await client.clusters.setAutoBoost("NmQpXr", {"sku": "small_to_medium", "monthly_limit": 3});
```

### Network

```dart
await client.network.list();
await client.network.create({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"});
await client.network.assign({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"});
await client.network.unassign({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"});
await client.network.switchTo({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"});
await client.network.release({"ip_address_id": "IpQwEr"});
await client.network.warmup({"ip_address_id": "IpQwEr", "warmup_mode": "slow"});
```

`switch` is a reserved word in Dart. The method is `switchTo`. It posts `/network/switch`.

### IP pools

```dart
await client.ipPools.list(classification: "bulk");
await client.ipPools.get("PoOlIp");
await client.ipPools.create({"name": "site_123", "classification": "bulk", "warmup_overflow": true});
await client.ipPools.update("PoOlIp", {"name": "site_123_bulk", "warmup_overflow": false});
await client.ipPools.delete("PoOlIp");
await client.ipPools.addIp("PoOlIp", {"ip_address_id": "IpQwEr", "weight": 100});
await client.ipPools.removeIp("PoOlIp", {"ip_address_id": "IpQwEr"});
await client.ipPools.attach("PoOlIp", {"cluster_id": "NmQpXr"});
await client.ipPools.detach("PoOlIp", {"cluster_id": "NmQpXr"});
```

### Sending domains

```dart
await client.sendingDomains.list();
await client.sendingDomains.get("HsVtYk");
await client.sendingDomains.create({
  "sending_domain": {"name": "mail.example.com", "tenant_id": "WbLcFd"},
});
await client.sendingDomains.update("HsVtYk", {
  "sending_domain": {"dkim_selector": "s1", "dkim_manual": true},
});
await client.sendingDomains.refresh("HsVtYk");
await client.sendingDomains.verify("HsVtYk");
await client.sendingDomains.suspend("HsVtYk");
await client.sendingDomains.resume("HsVtYk");
await client.sendingDomains.makePrimary("HsVtYk");
await client.sendingDomains.delete("HsVtYk");
await client.sendingDomains.flushQueue("HsVtYk");
await client.sendingDomains.move("HsVtYk", {
  "sending_domain": {"tenant_id": "WbLcFd"},
});
final check = await client.sendingDomains.canISendThis("HsVtYk");
await client.sendingDomains.canISendThisResult("HsVtYk", check["token"]);
```

### Tenants

```dart
await client.tenants.list();
await client.tenants.get("WbLcFd");
await client.tenants.create({
  "tenant": {"name": "Acme Florist"},
});
await client.tenants.delete("WbLcFd");
await client.tenants.update("WbLcFd", {
  "tenant": {"suppress_hard_bounces": false},
});
await client.tenants.suspend("WbLcFd");
await client.tenants.resume("WbLcFd");
```

### Inboxes

```dart
await client.inboxes.list();
await client.inboxes.get("PqRzMn");
await client.inboxes.create({
  "inbox": {
    "name": "agent",
    "webhook_url": "https://hooks.example.com/mail",
    "host": "inbound.example.com",
    "forward_to": "you@example.com",
  },
});
await client.inboxes.verify("PqRzMn");
await client.inboxes.delete("PqRzMn");
await client.inboxes.update("PqRzMn", {
  "inbox": {"webhook_url": "https://hooks.example.com/mail", "webhook_format": "json"},
});
```

### Messages

```dart
await client.messages.list("PqRzMn");
await client.messages.get("PqRzMn", "GxTyVu");
await client.messages.downloadAttachment("PqRzMn", "GxTyVu", 1);
```

### Outbound messages

```dart
await client.outboundMessages.list(q: "receipt", before: "OuTbMs", limit: 25);
await client.outboundMessages.get("OuTbMs");
final String eml = await client.outboundMessages.raw("OuTbMs");
await client.outboundMessages.downloadAttachment("OuTbMs", 1);
await client.outboundRetention.get();
await client.outboundRetention.update({
  "team": {"outbound_retention_days": 45},
});
```

### Events

```dart
await client.events.listTeam();
await client.events.list("NmQpXr");
await client.events.get("JkLmNp");
```

### SMTP credentials

```dart
await client.smtpCredentials.create("NmQpXr", {
  "smtp_credential": {"tenant_id": "WbLcFd"},
});
await client.smtpCredentials.delete("NmQpXr", "RvWsXq");
await client.smtpCredentials.enable("NmQpXr", "RvWsXq");
```

### Webhooks

```dart
await client.webhooks.list();
await client.webhooks.get("CdFgHj");
await client.webhooks.create({
  "webhook_endpoint": {
    "url": "https://hooks.example.com/capsule",
    "event_types": ["delivered", "bounce"],
    "cluster_id": "NmQpXr",
  },
});
await client.webhooks.update("CdFgHj", {
  "webhook_endpoint": {"enabled": false, "event_types": ["delivered", "bounce"]},
});
await client.webhooks.delete("CdFgHj");
await client.webhooks.sendTest("CdFgHj");
```

### Templates

```dart
await client.templates.list();
await client.templates.get("welcome");
await client.templates.create({
  "email_template": {
    "name": "Welcome",
    "alias": "welcome",
    "subject": "Hi {{ name }}",
    "html": "<p>Hi {{ name }}</p>",
  },
});
await client.templates.update("TpLmQr", {
  "email_template": {"subject": "Welcome, {{ name }}"},
});
await client.templates.publish("TpLmQr");
await client.templates.duplicate("TpLmQr");
await client.templates.delete("TpLmQr");
```

Send uses the published snapshot. `get` and member routes accept the public id or the alias.

### Suppressions

```dart
await client.suppressions.list();
await client.suppressions.create({
  "suppression": {"email": "blocked@example.com", "tenant_id": "WbLcFd"},
});
await client.suppressions.import({
  "emails": ["blocked@example.com", "old@example.com"],
  "tenant_id": "WbLcFd",
});
await client.suppressions.delete("YtReWq");
await client.suppressions.bulkDelete({
  "emails": ["blocked@example.com", "old@example.com"],
  "reason": "bounce",
  "tenant_id": "WbLcFd",
  "before": "2026-02-01T00:00:00Z",
});
```

### Firewall

```dart
await client.firewall.get();
await client.firewall.update({
  "firewall": {
    "enabled_checks": ["temp_providers", "plus_addressing"],
  },
});
await client.firewall.addEntry({
  "firewall_entry": {"list": "deny", "value": "mailinator.com"},
});
await client.firewall.deleteEntry("BnMkLo");
```

### DKIM signing

```dart
await client.dkimSigning.get();
await client.dkimSigning.update({
  "team": {"sign_with_primary_domain": false},
});
```

### Recipients, analytics, and status

```dart
await client.recipients.get("you@example.com");
await client.analytics.get(
  since: "2026-11-01",
  until: "2026-11-28",
  dimension: "domain",
  minProcessed: 100,
  compare: true,
);
await client.status.get();
```

Only the query parameters you pass are sent.

### Planned sends

```dart
await client.plannedSends.list();
await client.plannedSends.get("PlAnSd");
await client.plannedSends.create({
  "planned_send": {
    "cluster_id": "NmQpXr",
    "volume_per_hour": 500,
    "scheduled_for": "2026-09-21T09:00:00Z",
    "name": "Launch",
  },
});
await client.plannedSends.cancel("PlAnSd");
```

### Support tickets

```dart
await client.supportTickets.list(all: true);
await client.supportTickets.get("SuPtKt");
await client.supportTickets.create({
  "support_ticket": {
    "subject": "Forwarded mail bounces with SPF fail",
    "category": "receiving",
    "body": "Mail forwarded from our support address bounces.",
  },
});
await client.supportTickets.reply("SuPtKt", {
  "support_ticket_message": {"body": "It still bounces."},
});
```

### ShieldShiba sites

```dart
await client.shieldSites.list();
await client.shieldSites.get("ShLdSt");
await client.shieldSites.create({
  "shield_site": {
    "name": "Signup",
    "allowed_hostnames": "acme.com,app.acme.com",
    "block_hosting": true,
    "block_free_email": false,
  },
});
await client.shieldSites.update("ShLdSt", {
  "shield_site": {"block_free_email": true},
});
await client.shieldSites.rotateSecret("ShLdSt");
await client.shieldSites.delete("ShLdSt");
```

## Verify webhooks

HMAC-SHA256 of `{timestamp}.{rawBody}` against `X-Capsule-Signature`.

```dart
final ok = Webhooks.verify(secret, body, signature, timestamp);
```

## Errors and throttling

Non-2xx responses throw `ApiException` with `error`, `field`, and `message`.

```dart
try {
  await client.emails.send({...});
} on ApiException catch (e) {
  print(e.error);
  print(e.field);
  print(e.message);
}
```

A `429` response with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour. The client does not delay for you. In a queued job, catch `ApiException` and check `e.error == "throttled"` before sending again. `e.statusCode` is the HTTP status.

Team-scoped calls throw `StateError` when `teamId` is missing.

## Contributing

```sh
dart test
dart analyze
dart format --output=none --set-exit-if-changed .
```
