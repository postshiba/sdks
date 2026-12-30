# PostShiba Ruby

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

Ruby library for the PostShiba API.

## Installation

Add this line to your application's Gemfile:

```ruby
gem "postshiba", git: "https://github.com/postshiba/postshiba-ruby.git"
```

Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

## How It Works

`PostShiba.new` returns a client that sends JSON to `/api/v1`. Every request uses `Authorization: Bearer`. The default host is `https://app.postshiba.com`. Team-scoped calls need `team_id` on the client. `GET /users/me` does not return one.

## Send an email

```ruby
postshiba = PostShiba.new(api_key: "ps_...", team_id: "KjkAJW")

postshiba.send_email(
  from: "hello@mail.example.com",
  to: ["you@example.com"],
  subject: "Hello",
  html: "<p>Hello</p>",
  text: "Hello"
)
```

Pass `cluster_id` to send `X-Capsule-Cluster-Id`. The path stays `POST /api/v1/emails`.

```ruby
postshiba.send_email(body, cluster_id: "NmQpXr")
```

### Send a calendar invitation

Pass the UTF-8 iCalendar text directly. Use `REQUEST` for invitations and updates, `CANCEL` for cancellations, or `REPLY` for RSVPs. The `METHOD` inside `invite.ics` must match `calendar[:method]`.

```ruby
ics = File.read("invite.ics", encoding: "UTF-8")
postshiba.send_email({
  from: "hello@mail.example.com",
  to: ["you@example.com"],
  subject: "Team meeting",
  text: "Join us for the team meeting.",
  calendar: {method: "REQUEST", content: ics}
})
```

PostShiba sends `text/calendar` alongside the other message bodies. Use `attachments` when you want a downloadable `.ics` file.

### Send in bulk

Send up to 1,000 `messages` in one request. Each message has `to`, an optional `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values.

```ruby
postshiba.send_bulk_email(
  from: "Party <hello@mail.example.com>",
  subject: "{{ name }}, you're invited",
  html: "<p>RSVP at {{ rsvp_url }}</p>",
  text: "RSVP at {{ rsvp_url }}",
  reply_to: "rsvp+{{ guest_id }}@inbox.example.com",
  headers: {
    "List-Unsubscribe" => "<{{ unsubscribe_url }}>",
    "List-Unsubscribe-Post" => "List-Unsubscribe=One-Click"
  },
  unique_args: {event_id: "evt_1"},
  reference: "invites-2026-11-28",
  messages: [
    {
      to: "ada@example.com",
      name: "Ada",
      variables: {guest_id: "g1", rsvp_url: "https://example.com/r/g1", unsubscribe_url: "https://example.com/u/g1"},
      unique_args: {invite_id: "inv_1"}
    }
  ]
)
```

Bulk send takes `cluster_id` like `send_email`, but no idempotency key. Set `reference` and check `list_bulk_sends(reference: ...)` before retrying a request that timed out.

Cluster send takes an idempotency key and a sandbox flag:

```ruby
postshiba.send_on_cluster(
  4,
  {from: "hello@mail.example.com", to: ["you@example.com"], subject: "Hello", text: "Hello"},
  idempotency_key: "send-1",
  sandbox: true
)
```

## ActionMailer

```ruby
# config/environments/production.rb
config.action_mailer.delivery_method = :postshiba
config.action_mailer.postshiba_settings = {
  api_key: ENV["POSTSHIBA_API_KEY"]
}
```

Then `deliver_now` on any mailer. `to`, `from`, `subject`, `html`, `text`, and attachments map to `send_email`.

Set `cluster_id` in `postshiba_settings` to send `X-Capsule-Cluster-Id`. A mail header of that name wins and is not copied into the JSON body.

```ruby
config.action_mailer.postshiba_settings = {
  api_key: ENV["POSTSHIBA_API_KEY"],
  cluster_id: "NmQpXr"
}

mail.header["X-Capsule-Cluster-Id"] = "NmQpXr"
```

Without Rails, require the adapter yourself:

```ruby
require "postshiba/action_mailer"
```

### Calendar invitations with Action Mailer

If your mailer already builds a `text/calendar` alternative with a matching `METHOD`, run `bundle update postshiba` and restart your app and mail workers. The adapter forwards that part automatically.

If you currently use `attachments["invite.ics"]`, replace that assignment with a calendar body in your mailer:

```ruby
def invitation(ics)
  mail(from: "hello@mail.example.com", to: "you@example.com", subject: "Team meeting") do |format|
    format.text { "Join us for the team meeting." }
    format.text(content_type: "text/calendar; charset=UTF-8; method=REQUEST") { ics }
  end
end
```

Use one calendar body per message. Check the received message source for `text/calendar` with `method=REQUEST` inside `multipart/alternative`.

## API

```ruby
postshiba = PostShiba.new(api_key: "ps_...", team_id: "KjkAJW", base_url: "https://app.postshiba.com")
```

Users

```ruby
postshiba.users_me
```

Emails

```ruby
postshiba.send_email(from: "hello@mail.example.com", to: ["you@example.com"], subject: "Hello", text: "Hello")
postshiba.send_email({from: "hello@mail.example.com", to: ["you@example.com"], subject: "Hello", text: "Hello"}, cluster_id: "NmQpXr")
postshiba.send_on_cluster("NmQpXr", {from: "hello@mail.example.com", to: ["you@example.com"], subject: "Hello", text: "Hello"}, sandbox: true)
postshiba.send_email(to: ["you@example.com"], template: {id: "welcome", variables: {name: "Ada"}})
postshiba.send_bulk_email(bulk_body, cluster_id: "NmQpXr")
postshiba.list_bulk_sends(reference: "invites-2026-11-28")
postshiba.get_bulk_send("bLkSnD")
```

Clusters

```ruby
postshiba.list_clusters
postshiba.get_cluster(4)
postshiba.create_cluster(cluster: {name: "edge", size: "small", region: "manual", plan: "nano"})
postshiba.update_cluster(4, cluster: {plan: "small"})
postshiba.suspend_cluster(4)
postshiba.resume_cluster(4)
postshiba.delete_cluster(4)
postshiba.boost_cluster("NmQpXr", sku: "small_to_large")
postshiba.extend_cluster_boost("NmQpXr", idempotency_key: "extend-1")
postshiba.cancel_cluster_boost("NmQpXr")
postshiba.reactivate_cluster("NmQpXr")
postshiba.set_cluster_auto_boost("NmQpXr", sku: "small_to_medium", monthly_limit: 3)
```

Network

```ruby
postshiba.list_network
postshiba.create_network(ip_address_id: "IpQwEr", cluster_id: "NmQpXr")
postshiba.assign_network(ip_address_id: "IpQwEr", cluster_id: "NmQpXr")
postshiba.unassign_network(ip_address_id: "IpQwEr", cluster_id: "NmQpXr")
postshiba.switch_network(ip_address_id: "IpQwEr", cluster_id: "NmQpXr")
postshiba.release_network(ip_address_id: "IpQwEr")
postshiba.warmup_network(ip_address_id: "IpQwEr", warmup_mode: "slow")
```

IP pools

```ruby
postshiba.list_ip_pools(classification: "bulk")
postshiba.get_ip_pool("PoOlIp")
postshiba.create_ip_pool(name: "site_123", classification: "bulk", warmup_overflow: true)
postshiba.update_ip_pool("PoOlIp", name: "site_123_bulk", warmup_overflow: false)
postshiba.delete_ip_pool("PoOlIp")
postshiba.add_ip_pool_ip("PoOlIp", ip_address_id: "IpQwEr", weight: 100)
postshiba.remove_ip_pool_ip("PoOlIp", ip_address_id: "IpQwEr")
postshiba.attach_ip_pool("PoOlIp", cluster_id: "NmQpXr")
postshiba.detach_ip_pool("PoOlIp", cluster_id: "NmQpXr")
```

Sending domains

```ruby
postshiba.list_sending_domains
postshiba.get_sending_domain(8)
postshiba.create_sending_domain(sending_domain: {name: "mail.example.com", tenant_id: "WbLcFd"})
postshiba.update_sending_domain("HsVtYk", sending_domain: {dkim_selector: "s1", dkim_manual: true})
postshiba.refresh_sending_domain("HsVtYk")
postshiba.verify_sending_domain(8)
postshiba.suspend_sending_domain(8)
postshiba.resume_sending_domain(8)
postshiba.make_sending_domain_primary(8)
postshiba.delete_sending_domain(8)
postshiba.flush_sending_domain_queue("HsVtYk")
postshiba.move_sending_domain("HsVtYk", sending_domain: {tenant_id: "WbLcFd"})
started = postshiba.can_i_send_this("HsVtYk")
postshiba.can_i_send_this_result("HsVtYk", token: started["token"])
```

Tenants

```ruby
postshiba.list_tenants
postshiba.get_tenant(12)
postshiba.create_tenant(tenant: {name: "Acme Florist"})
postshiba.delete_tenant(12)
postshiba.update_tenant("WbLcFd", tenant: {suppress_hard_bounces: false})
postshiba.suspend_tenant("WbLcFd")
postshiba.resume_tenant("WbLcFd")
```

Inboxes

```ruby
postshiba.list_inboxes
postshiba.get_inbox(3)
postshiba.create_inbox(inbox: {name: "agent", webhook_url: "https://hooks.example.com/mail", host: "inbound.example.com", forward_to: "you@example.com"})
postshiba.verify_inbox(3)
postshiba.delete_inbox(3)
postshiba.update_inbox("PqRzMn", inbox: {webhook_url: "https://hooks.example.com/mail", webhook_format: "json"})
```

Messages

```ruby
postshiba.list_messages(3)
postshiba.get_message("PqRzMn", "GxTyVu")
postshiba.download_attachment("PqRzMn", "GxTyVu", 1)
```

Outbound messages

```ruby
postshiba.list_outbound_messages(q: "ada@example.com", before: "OuTbMs", limit: 50)
postshiba.get_outbound_message("OuTbMs")
postshiba.get_raw_outbound_message("OuTbMs") # message/rfc822 string
postshiba.download_outbound_attachment("OuTbMs", 1)
postshiba.get_outbound_retention
postshiba.update_outbound_retention(team: {outbound_retention_days: 45})
```

DKIM signing

```ruby
postshiba.get_dkim_signing
postshiba.update_dkim_signing(team: {sign_with_primary_domain: false})
```

Recipients, analytics, and status

```ruby
postshiba.get_recipient(email: "dest@example.com")
postshiba.get_analytics(since: "2026-09-15T12:00:00Z", until: "2026-09-16T12:00:00Z", dimension: "mx_provider", compare: true)
postshiba.get_status
```

`get_analytics` also takes `min_processed`, `compare_since`, and `compare_until`. Only the options you pass are sent.

Planned sends

```ruby
postshiba.list_planned_sends
postshiba.get_planned_send("PlAnSd")
postshiba.create_planned_send(planned_send: {cluster_id: "NmQpXr", volume_per_hour: 500, scheduled_for: "2026-09-21T09:00:00Z", name: "Launch"})
postshiba.cancel_planned_send("PlAnSd")
```

Support tickets

```ruby
postshiba.list_support_tickets(all: true)
postshiba.get_support_ticket("SuPtKt")
postshiba.create_support_ticket(support_ticket: {subject: "Forwarded mail bounces", category: "receiving", body: "..."})
postshiba.reply_to_support_ticket("SuPtKt", support_ticket_message: {body: "It still bounces."})
```

Events

```ruby
postshiba.list_team_events
postshiba.list_events(4)
postshiba.get_event(44)
```

SMTP credentials

```ruby
postshiba.create_smtp_credential("NmQpXr", smtp_credential: {tenant_id: "WbLcFd"})
postshiba.delete_smtp_credential("NmQpXr", "RvWsXq")
postshiba.enable_smtp_credential("NmQpXr", "RvWsXq")
```

Webhooks

```ruby
postshiba.list_webhooks
postshiba.get_webhook(2)
postshiba.create_webhook(webhook_endpoint: {url: "https://hooks.example.com/capsule", event_types: ["delivered"], cluster_id: "NmQpXr"})
postshiba.update_webhook(2, webhook_endpoint: {enabled: false, event_types: ["delivered", "bounce"]})
postshiba.delete_webhook(2)
postshiba.send_test_webhook("CdFgHj")
```

Templates

```ruby
postshiba.list_templates
postshiba.get_template("welcome")
postshiba.create_template(email_template: {name: "Welcome", alias: "welcome", subject: "Hi {{ name }}", html: "<p>Hi {{ name }}</p>"})
postshiba.update_template("TpLmQr", email_template: {subject: "Welcome, {{ name }}"})
postshiba.publish_template("TpLmQr")
postshiba.duplicate_template("TpLmQr")
postshiba.delete_template("TpLmQr")
```

Send uses the published snapshot. `get_template` and member routes accept the public id or the alias.

Suppressions

```ruby
postshiba.list_suppressions
postshiba.create_suppression(suppression: {email: "blocked@example.com", tenant_id: "WbLcFd"})
postshiba.import_suppressions(emails: ["blocked@example.com", "old@example.com"], tenant_id: "WbLcFd")
postshiba.delete_suppression(7)
postshiba.bulk_delete_suppressions(emails: ["blocked@example.com"], reason: "bounce", tenant_id: "WbLcFd", before: "2026-02-01T00:00:00Z")
```

Firewall

```ruby
postshiba.get_firewall
postshiba.update_firewall(firewall: {enabled_checks: ["temp_providers"]})
postshiba.add_firewall_entry(firewall_entry: {list: "deny", value: "mailinator.com"})
postshiba.delete_firewall_entry(3)
```

ShieldShiba sites

```ruby
postshiba.list_shield_sites
postshiba.get_shield_site("ShLdSt")
postshiba.create_shield_site(shield_site: {name: "Signup", allowed_hostnames: "acme.com,app.acme.com", block_hosting: true, block_free_email: false})
postshiba.update_shield_site("ShLdSt", shield_site: {block_free_email: true})
postshiba.rotate_shield_site_secret("ShLdSt")
postshiba.delete_shield_site("ShLdSt")
```

## Verify webhooks

```ruby
PostShiba::Webhooks.verify(
  payload: request.raw_post,
  signature: request.headers["X-Capsule-Signature"],
  secret: ENV["POSTSHIBA_WEBHOOK_SECRET"],
  timestamp: params[:timestamp]
)
```

HMAC-SHA256 of `{timestamp}.{raw body}`, compared to `X-Capsule-Signature` after a `sha256=` prefix is stripped.

## Errors and throttling

Non-2xx responses raise `PostShiba::Error` with `error`, `field`, and `message` from the JSON body.

```ruby
begin
  postshiba.send_email(from: "bad@example.com", to: ["you@example.com"], subject: "Hello")
rescue PostShiba::Error => e
  e.error
  e.field
  e.message
end
```

A `429` response with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour. ActionMailer does not delay for you. In a queued job, rescue `PostShiba::Error` and check `e.error == "throttled"` before delivering again.

A team-scoped call without `team_id` raises `ArgumentError`.

## Contributing

```sh
bundle exec rake test
```
