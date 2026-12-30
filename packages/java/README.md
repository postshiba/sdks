# PostShiba Java

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

Java client for the PostShiba API.

## Installation

```xml
<dependency>
	<groupId>com.postshiba</groupId>
	<artifactId>postshiba</artifactId>
	<version>0.2.0</version>
</dependency>
```

Not on Maven Central yet. Clone [postshiba/postshiba-java](https://github.com/postshiba/postshiba-java) and `./mvnw install`. Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks). Requires Java 17.

## How It Works

`PostShiba` is a thin HTTPS client. Pass a platform application token. Calls go to `https://app.postshiba.com/api/v1` unless you set `baseUrl`. Team-scoped paths need `teamId`. `GET /users/me` does not return one.

## Send an email

```java
PostShiba client = new PostShiba("ps_...");

client.emails.send(Map.of(
	"from", "hello@mail.example.com",
	"to", List.of("you@example.com"),
	"subject", "PostShiba test",
	"text", "hello from PostShiba",
	"html", "<p>hello from PostShiba</p>"
));
```

Pass a cluster id to pin `X-Capsule-Cluster-Id`. Omit it and the header is not sent.

```java
client.emails.send(body, new PostShiba.SendOptions().clusterId("NmQpXr"));
```

Cluster send can add `Idempotency-Key` and `"sandbox": true`.

```java
PostShiba client = new PostShiba("ps_...", new PostShiba.Options().teamId("KjkAJW"));

client.emails.sendOnCluster(
	"NmQpXr",
	body,
	new PostShiba.SendOnClusterOptions().idempotencyKey("idem-1").sandbox(true)
);
```

## Send a calendar invitation

Use a UTF-8 iCalendar string for `ics`. Match its `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). Use `attachments` for downloadable `.ics` files.

```java
client.emails.send(Map.of(
    "from", "hello@mail.example.com", "to", List.of("you@example.com"),
    "subject", "Team meeting", "text", "Join us for the team meeting.",
    "calendar", Map.of("method", "REQUEST", "content", ics)
));
```

## Send in bulk

Send up to 1,000 `messages` in one request. Each message has `to` and can add `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values.

```java
client.emails.sendBulk(Map.of(
	"from", "Party <hello@mail.example.com>",
	"subject", "{{ name }}, you're invited",
	"html", "<p>RSVP at {{ rsvp_url }}</p>",
	"text", "RSVP at {{ rsvp_url }}",
	"reply_to", "rsvp+{{ guest_id }}@inbox.example.com",
	"headers", Map.of(
		"List-Unsubscribe", "<{{ unsubscribe_url }}>",
		"List-Unsubscribe-Post", "List-Unsubscribe=One-Click"
	),
	"unique_args", Map.of("event_id", "evt_1"),
	"reference", "invites-2026-11-28",
	"messages", List.of(Map.of(
		"to", "ada@example.com",
		"name", "Ada",
		"variables", Map.of(
			"guest_id", "g1",
			"rsvp_url", "https://example.com/r/g1",
			"unsubscribe_url", "https://example.com/u/g1"
		),
		"unique_args", Map.of("invite_id", "inv_1")
	))
));
```

Bulk send takes no `Idempotency-Key`. Set `reference`, and if a request times out, check `listBulk` before you retry. Pass `SendOptions` to pin a cluster, as with `send`.

```java
client.emails.listBulk(new PostShiba.ListBulkOptions().reference("invites-2026-11-28"));
```

## API

```java
PostShiba client = new PostShiba("ps_...", new PostShiba.Options().teamId("KjkAJW"));
```

Override `baseUrl` when you are not on production.

```java
new PostShiba("ps_...", new PostShiba.Options().teamId("KjkAJW").baseUrl("https://app.postshiba.com"));
```

### Users

```java
client.users.me();
```

### Emails

```java
client.emails.send(body);
client.emails.send(body, new PostShiba.SendOptions().clusterId("NmQpXr"));
client.emails.sendOnCluster("NmQpXr", body, new PostShiba.SendOnClusterOptions().sandbox(true));
client.emails.send(Map.of(
	"to", List.of("you@example.com"),
	"template", Map.of("id", "welcome", "variables", Map.of("name", "Ada"))
));
client.emails.sendBulk(bulkBody);
client.emails.sendBulk(bulkBody, new PostShiba.SendOptions().clusterId("NmQpXr"));
client.emails.listBulk(new PostShiba.ListBulkOptions().reference("invites-2026-11-28"));
client.emails.getBulk("bLkSnD");
```

### Clusters

```java
client.clusters.list();
client.clusters.get("NmQpXr");
client.clusters.create(Map.of("cluster", Map.of("name", "edge", "size", "small", "region", "manual", "plan", "nano")));
client.clusters.update("NmQpXr", Map.of("cluster", Map.of("plan", "small")));
client.clusters.suspend("NmQpXr");
client.clusters.resume("NmQpXr");
client.clusters.delete("NmQpXr");
client.clusters.boost("NmQpXr", Map.of("sku", "small_to_large"));
client.clusters.extendBoost("NmQpXr", Map.of("idempotency_key", "extend-1"));
client.clusters.cancelBoost("NmQpXr");
client.clusters.reactivate("NmQpXr");
client.clusters.setAutoBoost("NmQpXr", Map.of("sku", "small_to_medium", "monthly_limit", 3));
```

### Network

```java
client.network.list();
client.network.create(Map.of("ip_address_id", "IpQwEr", "cluster_id", "NmQpXr"));
client.network.assign(Map.of("ip_address_id", "IpQwEr", "cluster_id", "NmQpXr"));
client.network.unassign(Map.of("ip_address_id", "IpQwEr", "cluster_id", "NmQpXr"));
client.network.switch_(Map.of("ip_address_id", "IpQwEr", "cluster_id", "NmQpXr"));
client.network.release(Map.of("ip_address_id", "IpQwEr"));
client.network.warmup(Map.of("ip_address_id", "IpQwEr", "warmup_mode", "slow"));
```

`switch` and `import` are Java keywords, so those methods are `switch_` and `import_`.

### IP pools

```java
client.ipPools.list();
client.ipPools.list(new PostShiba.IpPoolListOptions().classification("bulk"));
client.ipPools.get("PoOlIp");
client.ipPools.create(Map.of("name", "site_123", "classification", "bulk", "warmup_overflow", true));
client.ipPools.update("PoOlIp", Map.of("name", "site_123_bulk", "warmup_overflow", false));
client.ipPools.delete("PoOlIp");
client.ipPools.addIp("PoOlIp", Map.of("ip_address_id", "IpQwEr", "weight", 100));
client.ipPools.removeIp("PoOlIp", Map.of("ip_address_id", "IpQwEr"));
client.ipPools.attach("PoOlIp", Map.of("cluster_id", "NmQpXr"));
client.ipPools.detach("PoOlIp", Map.of("cluster_id", "NmQpXr"));
```

### Sending domains

```java
client.sendingDomains.list();
client.sendingDomains.get("HsVtYk");
client.sendingDomains.create(Map.of("sending_domain", Map.of("name", "mail.example.com", "tenant_id", "WbLcFd")));
client.sendingDomains.update("HsVtYk", Map.of("sending_domain", Map.of("dkim_selector", "s1", "dkim_manual", true)));
client.sendingDomains.refresh("HsVtYk");
client.sendingDomains.verify("HsVtYk");
client.sendingDomains.suspend("HsVtYk");
client.sendingDomains.resume("HsVtYk");
client.sendingDomains.makePrimary("HsVtYk");
client.sendingDomains.delete("HsVtYk");
client.sendingDomains.flushQueue("HsVtYk");
client.sendingDomains.move("HsVtYk", Map.of("sending_domain", Map.of("tenant_id", "WbLcFd")));
client.sendingDomains.canISendThis("HsVtYk");
client.sendingDomains.canISendThisResult("HsVtYk", "tok_cist");
```

### Tenants

```java
client.tenants.list();
client.tenants.get("WbLcFd");
client.tenants.create(Map.of("tenant", Map.of("name", "Acme Florist")));
client.tenants.delete("WbLcFd");
client.tenants.update("WbLcFd", Map.of("tenant", Map.of("suppress_hard_bounces", false)));
client.tenants.suspend("WbLcFd");
client.tenants.resume("WbLcFd");
```

### Inboxes

```java
client.inboxes.list();
client.inboxes.get("PqRzMn");
client.inboxes.create(Map.of(
	"inbox",
	Map.of(
		"name", "agent",
		"webhook_url", "https://hooks.example.com/mail",
		"host", "inbound.example.com",
		"forward_to", "you@example.com"
	)
));
client.inboxes.verify("PqRzMn");
client.inboxes.delete("PqRzMn");
client.inboxes.update("PqRzMn", Map.of(
	"inbox",
	Map.of("webhook_url", "https://hooks.example.com/mail", "webhook_format", "json")
));
```

### Messages

```java
client.messages.list("PqRzMn");
client.messages.get("PqRzMn", "GxTyVu");
client.messages.downloadAttachment("PqRzMn", "GxTyVu", 1);
```

### Events

```java
client.events.listTeam();
client.events.list("NmQpXr");
client.events.get("JkLmNp");
```

### SMTP credentials

```java
client.smtpCredentials.create("NmQpXr", Map.of("smtp_credential", Map.of("tenant_id", "WbLcFd")));
client.smtpCredentials.delete("NmQpXr", "RvWsXq");
client.smtpCredentials.enable("NmQpXr", "RvWsXq");
```

Create returns `password`. Delete does not.

### Webhooks

```java
client.webhooks.list();
client.webhooks.get("CdFgHj");
client.webhooks.create(Map.of(
	"webhook_endpoint",
	Map.of("url", "https://hooks.example.com/capsule", "event_types", List.of("delivered", "bounce"), "cluster_id", "NmQpXr")
));
client.webhooks.update("CdFgHj", Map.of(
	"webhook_endpoint",
	Map.of("enabled", false, "event_types", List.of("delivered", "bounce"))
));
client.webhooks.delete("CdFgHj");
client.webhooks.sendTest("CdFgHj");
```

List and update omit `secret`. Get and create return it.

### Templates

```java
client.templates.list();
client.templates.get("welcome");
client.templates.create(Map.of(
	"email_template",
	Map.of("name", "Welcome", "alias", "welcome", "subject", "Hi {{ name }}", "html", "<p>Hi {{ name }}</p>")
));
client.templates.update("TpLmQr", Map.of("email_template", Map.of("subject", "Welcome, {{ name }}")));
client.templates.publish("TpLmQr");
client.templates.duplicate("TpLmQr");
client.templates.delete("TpLmQr");
```

Send uses the published snapshot. `get` and member routes accept the public id or the alias.

### Suppressions

```java
client.suppressions.list();
client.suppressions.create(Map.of("suppression", Map.of("email", "blocked@example.com", "tenant_id", "WbLcFd")));
client.suppressions.import_(Map.of("emails", List.of("blocked@example.com", "old@example.com"), "tenant_id", "WbLcFd"));
client.suppressions.delete("YtReWq");
client.suppressions.bulkDelete(Map.of(
	"emails", List.of("blocked@example.com", "old@example.com"),
	"reason", "bounce",
	"tenant_id", "WbLcFd",
	"before", "2026-02-01T00:00:00Z"
));
```

### Firewall

```java
client.firewall.get();
client.firewall.update(Map.of("firewall", Map.of("enabled_checks", List.of("temp_providers", "plus_addressing"))));
client.firewall.addEntry(Map.of("firewall_entry", Map.of("list", "deny", "value", "mailinator.com")));
client.firewall.deleteEntry("BnMkLo");
```

### Outbound messages

```java
client.outboundMessages.list();
client.outboundMessages.list(new PostShiba.OutboundMessageListOptions().q("receipt").before("OuTbMs").limit(25));
client.outboundMessages.get("OuTbMs");
String eml = client.outboundMessages.raw("OuTbMs");
byte[] file = client.outboundMessages.downloadAttachment("OuTbMs", 1);
```

`raw` returns the `message/rfc822` source as a string.

### Outbound retention

```java
client.outboundRetention.get();
client.outboundRetention.update(Map.of("team", Map.of("outbound_retention_days", 45)));
```

### DKIM signing

```java
client.dkimSigning.get();
client.dkimSigning.update(Map.of("team", Map.of("sign_with_primary_domain", false)));
```

### Recipients

```java
client.recipients.get("dest@example.com");
```

`recipients.get` needs `email` and `canISendThisResult` needs `token`. Both throw `IllegalArgumentException` without one.

### Analytics

```java
client.analytics.get();
client.analytics.get(new PostShiba.AnalyticsOptions()
	.since("2026-09-15T12:00:00Z")
	.until("2026-09-16T12:00:00Z")
	.dimension("mx_provider")
	.minProcessed(10)
	.compare(true));
```

Only the options you set go in the query string. `compareSince` and `compareUntil` are also available.

### Status

```java
client.status.get();
```

### Planned sends

```java
client.plannedSends.list();
client.plannedSends.get("PlAnSd");
client.plannedSends.create(Map.of(
	"planned_send",
	Map.of("cluster_id", "NmQpXr", "volume_per_hour", 500, "scheduled_for", "2026-09-21T09:00:00Z", "name", "Launch")
));
client.plannedSends.cancel("PlAnSd");
```

### Support tickets

```java
client.supportTickets.list();
client.supportTickets.list(new PostShiba.SupportTicketListOptions().all(true));
client.supportTickets.get("SuPtKt");
client.supportTickets.create(Map.of(
	"support_ticket",
	Map.of("subject", "Forwarded mail bounces with SPF fail", "category", "receiving", "body", "Mail forwarded from our support address bounces.")
));
client.supportTickets.reply("SuPtKt", Map.of("support_ticket_message", Map.of("body", "It still bounces for mail from example.com.")));
```

### ShieldShiba sites

```java
client.shieldSites.list();
client.shieldSites.get("ShLdSt");
client.shieldSites.create(Map.of(
	"shield_site",
	Map.of("name", "Signup", "allowed_hostnames", "acme.com, app.acme.com", "block_hosting", true, "block_free_email", false)
));
client.shieldSites.update("ShLdSt", Map.of("shield_site", Map.of("block_free_email", true)));
client.shieldSites.rotateSecret("ShLdSt");
client.shieldSites.delete("ShLdSt");
```

Responses are Jackson `JsonNode` trees. Request bodies are maps or other JSON-serializable objects.

## Verify webhooks

HMAC-SHA256 of `{timestamp}.{rawBody}` against `X-Capsule-Signature`. A `sha256=` prefix is stripped.

```java
boolean ok = client.webhooks.verify(secret, timestamp, rawBody, signature);
```

## Errors and throttling

Non-2xx responses throw `ApiError` with `error`, `field`, and `message` from the JSON body.

```java
try {
	client.emails.send(body);
} catch (ApiError e) {
	System.err.println(e.error + " " + e.field + " " + e.message);
}
```

A `429` response with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour. The client does not delay for you. In a queued worker, catch `ApiError` and check `e.error.equals("throttled")` before sending again.

A team-scoped call without `teamId` throws `IllegalStateException`.

## Contributing

```sh
./mvnw -q test
```
