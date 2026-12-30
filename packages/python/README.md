# PostShiba

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

Python client for the PostShiba API

## Installation

```sh
pip install git+https://github.com/postshiba/postshiba-python.git
```

Not on PyPI yet. Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

Django extra:

```sh
pip install "git+https://github.com/postshiba/postshiba-python.git#egg=postshiba[django]"
```

## How It Works

`PostShiba` sends JSON to `https://app.postshiba.com/api/v1` with a Bearer token. Pass `team_id` for team-scoped calls. `users.me` does not return a team id, so the client will not guess one.

## Send an email

```python
from postshiba import PostShiba

client = PostShiba("ps_...", team_id="KjkAJW")
client.emails.send({
	"from": "hello@mail.example.com",
	"to": ["you@example.com"],
	"subject": "Hello",
	"text": "Hi",
	"html": "<p>Hi</p>",
})
```

Pass `cluster_id` to send `X-Capsule-Cluster-Id`. The path stays `POST /api/v1/emails`.

```python
client.emails.send(body, cluster_id="NmQpXr")
```

### Send a calendar invitation

The `method` must match the calendar's `METHOD`: `REQUEST` for invitations and updates, `CANCEL` for cancellations, or `REPLY` for RSVPs.

```python
from pathlib import Path

ics = Path("invite.ics").read_text(encoding="utf-8")
client.emails.send({
    "from": "hello@mail.example.com", "to": ["you@example.com"],
    "subject": "Team meeting", "text": "Join us for the team meeting.",
    "calendar": {"method": "REQUEST", "content": ics},
})
```

### Send in bulk

Send up to 1,000 `messages` in one request. Each message has `to`, and optionally `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values.

```python
client.emails.send_bulk({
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
})
```

Bulk sends take no idempotency key. If a request times out, call `client.emails.list_bulk(reference="invites-2026-11-28")` before retrying.

## Django

```python
EMAIL_BACKEND = "postshiba.django.EmailBackend"
POSTSHIBA_API_KEY = "ps_..."
```

Django 6.1 and later can use `MAILERS` instead:

```python
MAILERS = {
	"default": {
		"BACKEND": "postshiba.django.EmailBackend",
	}
}
POSTSHIBA_API_KEY = "ps_..."
```

```python
from django.core.mail import EmailMultiAlternatives

message = EmailMultiAlternatives(
	subject="Hello",
	body="Hi",
	from_email="hello@mail.example.com",
	to=["you@example.com"],
)
message.attach_alternative("<p>Hi</p>", "text/html")
message.send()
```

The backend calls `emails.send` without a cluster id. Call the client yourself to pin a cluster. `import postshiba` does not load Django.

With Django, add one calendar alternative to `EmailMultiAlternatives` before `message.send()`. Use `attach()` for downloadable `.ics` files.

```python
message.attach_alternative(ics, "text/calendar; charset=UTF-8; method=REQUEST")
```

## API

### Users

```python
client.users.me()
```

### Emails

```python
client.emails.send(body)
client.emails.send(body, cluster_id="NmQpXr")
client.emails.send_on_cluster("NmQpXr", body, idempotency_key="idem-1", sandbox=True)
client.emails.send({
	"to": ["you@example.com"],
	"template": {"id": "welcome", "variables": {"name": "Ada"}},
})
client.emails.send_bulk(bulk_body, cluster_id="NmQpXr")
client.emails.list_bulk(reference="invites-2026-11-28")
client.emails.get_bulk("bLkSnD")
```

### Clusters

```python
client.clusters.list()
client.clusters.get("NmQpXr")
client.clusters.create({"cluster": {"name": "edge", "size": "small", "region": "manual", "plan": "nano"}})
client.clusters.update("NmQpXr", {"cluster": {"plan": "small"}})
client.clusters.suspend("NmQpXr")
client.clusters.resume("NmQpXr")
client.clusters.delete("NmQpXr")
client.clusters.boost("NmQpXr", {"sku": "small_to_large"})
client.clusters.extend_boost("NmQpXr", {"idempotency_key": "extend-1"})
client.clusters.cancel_boost("NmQpXr")
client.clusters.reactivate("NmQpXr")
client.clusters.set_auto_boost("NmQpXr", {"sku": "small_to_medium", "monthly_limit": 3})
```

### Network

```python
client.network.list()
client.network.create({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"})
client.network.assign({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"})
client.network.unassign({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"})
client.network.switch({"ip_address_id": "IpQwEr", "cluster_id": "NmQpXr"})
client.network.release({"ip_address_id": "IpQwEr"})
client.network.warmup({"ip_address_id": "IpQwEr", "warmup_mode": "slow"})
```

### IP pools

```python
client.ip_pools.list(classification="bulk")
client.ip_pools.get("PoOlIp")
client.ip_pools.create({"name": "site_123", "classification": "bulk", "warmup_overflow": True})
client.ip_pools.update("PoOlIp", {"name": "site_123_bulk", "warmup_overflow": False})
client.ip_pools.delete("PoOlIp")
client.ip_pools.add_ip("PoOlIp", {"ip_address_id": "IpQwEr", "weight": 100})
client.ip_pools.remove_ip("PoOlIp", {"ip_address_id": "IpQwEr"})
client.ip_pools.attach("PoOlIp", {"cluster_id": "NmQpXr"})
client.ip_pools.detach("PoOlIp", {"cluster_id": "NmQpXr"})
```

### Sending domains

```python
client.sending_domains.list()
client.sending_domains.get("HsVtYk")
client.sending_domains.create({"sending_domain": {"name": "mail.example.com", "tenant_id": "WbLcFd"}})
client.sending_domains.update("HsVtYk", {"sending_domain": {"dkim_selector": "s1", "dkim_manual": True}})
client.sending_domains.refresh("HsVtYk")
client.sending_domains.verify("HsVtYk")
client.sending_domains.suspend("HsVtYk")
client.sending_domains.resume("HsVtYk")
client.sending_domains.make_primary("HsVtYk")
client.sending_domains.delete("HsVtYk")
client.sending_domains.flush_queue("HsVtYk")
client.sending_domains.move("HsVtYk", {"sending_domain": {"tenant_id": "WbLcFd"}})
check = client.sending_domains.can_i_send_this("HsVtYk")
client.sending_domains.can_i_send_this_result("HsVtYk", check["token"])
```

### Tenants

```python
client.tenants.list()
client.tenants.get("WbLcFd")
client.tenants.create({"tenant": {"name": "Acme Florist"}})
client.tenants.update("WbLcFd", {"tenant": {"suppress_hard_bounces": False}})
client.tenants.suspend("WbLcFd")
client.tenants.resume("WbLcFd")
client.tenants.delete("WbLcFd")
```

### Inboxes

```python
client.inboxes.list()
client.inboxes.get("PqRzMn")
client.inboxes.create({
	"inbox": {
		"name": "agent",
		"webhook_url": "https://hooks.example.com/mail",
		"host": "inbound.example.com",
		"forward_to": "you@example.com",
	},
})
client.inboxes.update("PqRzMn", {"inbox": {"webhook_url": "https://hooks.example.com/mail", "webhook_format": "json"}})
client.inboxes.verify("PqRzMn")
client.inboxes.delete("PqRzMn")
```

### Messages

```python
client.messages.list("PqRzMn")
client.messages.get("PqRzMn", "GxTyVu")
client.messages.download_attachment("PqRzMn", "GxTyVu", 1)
```

### Outbound messages

```python
client.outbound_messages.list(q="receipt", before="OuTbMs", limit=25)
client.outbound_messages.get("OuTbMs")
client.outbound_messages.raw("OuTbMs")  # message/rfc822 as a string
client.outbound_messages.download_attachment("OuTbMs", 1)  # bytes
client.outbound_retention.get()
client.outbound_retention.update({"team": {"outbound_retention_days": 45}})
```

### DKIM signing

```python
client.dkim_signing.get()
client.dkim_signing.update({"team": {"sign_with_primary_domain": False}})
```

### Recipients, analytics, and status

```python
client.recipients.get("dest@example.com")
client.analytics.get(since="2026-09-15T12:00:00Z", until="2026-09-16T12:00:00Z", dimension="mx_provider", compare=True)
client.status.get()
```

`analytics.get` also takes `min_processed`, `compare_since`, and `compare_until`. Only the arguments you pass are sent.

### Planned sends

```python
client.planned_sends.list()
client.planned_sends.get("PlAnSd")
client.planned_sends.create({
	"planned_send": {"cluster_id": "NmQpXr", "volume_per_hour": 500, "scheduled_for": "2026-09-21T09:00:00Z", "name": "Launch"},
})
client.planned_sends.cancel("PlAnSd")
```

### Support tickets

```python
client.support_tickets.list(all=True)
client.support_tickets.get("SuPtKt")
client.support_tickets.create({
	"support_ticket": {"subject": "Forwarded mail bounces with SPF fail", "category": "receiving", "body": "..."},
})
client.support_tickets.reply("SuPtKt", {"support_ticket_message": {"body": "It still bounces."}})
```

### Events

```python
client.events.list_team()
client.events.list("NmQpXr")
client.events.get("JkLmNp")
```

### SMTP credentials

```python
client.smtp_credentials.create("NmQpXr", {"smtp_credential": {"tenant_id": "WbLcFd"}})
client.smtp_credentials.enable("NmQpXr", "RvWsXq")
client.smtp_credentials.delete("NmQpXr", "RvWsXq")
```

### Webhooks

```python
client.webhooks.list()
client.webhooks.get("CdFgHj")
client.webhooks.create({"webhook_endpoint": {"url": "https://hooks.example.com/capsule", "event_types": ["delivered"]}})
client.webhooks.update("CdFgHj", {"webhook_endpoint": {"enabled": False, "event_types": ["delivered", "bounce"]}})
client.webhooks.send_test("CdFgHj")
client.webhooks.delete("CdFgHj")
```

### Templates

```python
client.templates.list()
client.templates.get("welcome")
client.templates.create({
	"email_template": {
		"name": "Welcome",
		"alias": "welcome",
		"subject": "Hi {{ name }}",
		"html": "<p>Hi {{ name }}</p>",
	},
})
client.templates.update("TpLmQr", {"email_template": {"subject": "Welcome, {{ name }}"}})
client.templates.publish("TpLmQr")
client.templates.duplicate("TpLmQr")
client.templates.delete("TpLmQr")
```

Send uses the published snapshot. `get` and member routes accept the public id or the alias.

### Suppressions

```python
client.suppressions.list()
client.suppressions.create({"suppression": {"email": "blocked@example.com", "tenant_id": "WbLcFd"}})
client.suppressions.import_({"emails": ["blocked@example.com", "old@example.com"], "tenant_id": "WbLcFd"})
client.suppressions.bulk_delete({"emails": ["blocked@example.com"], "reason": "bounce", "tenant_id": "WbLcFd"})
client.suppressions.delete("YtReWq")
```

### Firewall

```python
client.firewall.get()
client.firewall.update({"firewall": {"enabled_checks": ["temp_providers"]}})
client.firewall.add_entry({"firewall_entry": {"list": "deny", "value": "mailinator.com"}})
client.firewall.delete_entry("BnMkLo")
```

### ShieldShiba sites

```python
client.shield_sites.list()
client.shield_sites.get("ShLdSt")
client.shield_sites.create({"shield_site": {"name": "Signup", "allowed_hostnames": "acme.com, app.acme.com"}})
client.shield_sites.update("ShLdSt", {"shield_site": {"block_free_email": True}})
client.shield_sites.rotate_secret("ShLdSt")
client.shield_sites.delete("ShLdSt")
```

## Verify webhooks

```python
ok = client.webhooks.verify(raw_body, request.headers["X-Capsule-Signature"], timestamp, secret)
```

The check is HMAC-SHA256 of `{timestamp}.{raw_body}` compared to `X-Capsule-Signature` after a `sha256=` prefix.

## Errors and throttling

Non-2xx responses raise `Error` with `error`, `field`, and `message`.

```python
from postshiba import Error

try:
	client.clusters.create({"cluster": {"name": "edge"}})
except Error as e:
	print(e.error, e.field, e.message)
```

A `429` response with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour. The Django backend does not delay for you. In a queued task, catch `Error` and check `e.error == "throttled"` before sending again.

Team-scoped calls raise if `team_id` is missing.

## Contributing

```sh
pip install -e ".[dev]"
python3 -m pytest
```
