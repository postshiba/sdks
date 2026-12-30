# PostShiba

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

Elixir client for the PostShiba API.

## Installation

Add to `mix.exs`:

```elixir
{:postshiba, git: "https://github.com/postshiba/postshiba-elixir.git"}
```

Not on Hex yet. Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

## How It Works

`PostShiba.new/3` sends JSON to `https://app.postshiba.com/api/v1` with a Bearer token. Team-scoped paths use the `team_id` argument. `GET /users/me` does not return a team id, so the client will not guess one.

## Send an email

```elixir
client = PostShiba.new(System.get_env("POSTSHIBA_API_KEY"), nil, "KjkAJW")

PostShiba.Emails.send(client, %{
  "from" => "hello@mail.example.com",
  "to" => ["you@example.com"],
  "subject" => "PostShiba test",
  "text" => "hello from PostShiba",
  "html" => "<p>hello from PostShiba</p>"
})
```

Pass a cluster id to pin `X-Capsule-Cluster-Id`. Omit it and the header is not sent.

```elixir
PostShiba.Emails.send(client, body, cluster_id: "NmQpXr")
```

Cluster send can set `Idempotency-Key` and `"sandbox": true`.

```elixir
PostShiba.Emails.send_on_cluster(client, "NmQpXr", body, idempotency_key: "idem-1", sandbox: true)
```

Template send posts `template` instead of `html` and `text`.

```elixir
PostShiba.Emails.send(client, %{
  "to" => ["you@example.com"],
  "template" => %{"id" => "welcome", "variables" => %{"name" => "Ada"}}
})
```

## Send a calendar invitation

Match the UTF-8 calendar's `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). Swoosh users can pass the same map with `Swoosh.Email.put_provider_option(email, :calendar, calendar)`.

```elixir
calendar = %{"method" => "REQUEST", "content" => File.read!("invite.ics")}
PostShiba.Emails.send(client, %{
  "from" => "hello@mail.example.com", "to" => ["you@example.com"],
  "subject" => "Team meeting", "text" => "Join us for the team meeting.",
  "calendar" => calendar
})
```

## Send in bulk

Send up to 1,000 `messages` in one request. Each message has `to`, an optional `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values.

```elixir
PostShiba.Emails.send_bulk(client, %{
  "from" => "Party <hello@mail.example.com>",
  "subject" => "{{ name }}, you're invited",
  "html" => "<p>RSVP at {{ rsvp_url }}</p>",
  "text" => "RSVP at {{ rsvp_url }}",
  "reply_to" => "rsvp+{{ guest_id }}@inbox.example.com",
  "headers" => %{
    "List-Unsubscribe" => "<{{ unsubscribe_url }}>",
    "List-Unsubscribe-Post" => "List-Unsubscribe=One-Click"
  },
  "unique_args" => %{"event_id" => "evt_1"},
  "reference" => "invites-2026-11-28",
  "messages" => [
    %{
      "to" => "ada@example.com",
      "name" => "Ada",
      "variables" => %{
        "guest_id" => "g1",
        "rsvp_url" => "https://example.com/r/g1",
        "unsubscribe_url" => "https://example.com/u/g1"
      },
      "unique_args" => %{"invite_id" => "inv_1"}
    }
  ]
})
```

Bulk send takes `cluster_id:` like `send`, but no idempotency key. Set `reference` and check `list_bulk(client, reference: ...)` before retrying a request that timed out.

## Phoenix and Swoosh

`PostShiba.Swoosh.Adapter` maps a `Swoosh.Email` to `emails.send`. Add `:swoosh` in your app. The core client compiles without it.

```elixir
# config/config.exs
config :my_app, MyApp.Mailer,
  adapter: PostShiba.Swoosh.Adapter,
  api_key: System.get_env("POSTSHIBA_API_KEY"),
  team_id: "KjkAJW"
```

Or pass a client:

```elixir
config :my_app, MyApp.Mailer,
  adapter: PostShiba.Swoosh.Adapter,
  client: PostShiba.new(System.get_env("POSTSHIBA_API_KEY"), nil, "KjkAJW")
```

The mapper copies `from`, `to`, `subject`, `html`, `text`, and attachments.

## API

### Users

```elixir
PostShiba.Users.me(client)
```

### Emails

```elixir
PostShiba.Emails.send(client, body)
PostShiba.Emails.send(client, body, cluster_id: "NmQpXr")
PostShiba.Emails.send_on_cluster(client, "NmQpXr", body, sandbox: true)
PostShiba.Emails.send(client, %{
  "to" => ["you@example.com"],
  "template" => %{"id" => "welcome", "variables" => %{"name" => "Ada"}}
})
PostShiba.Emails.send_bulk(client, bulk_body, cluster_id: "NmQpXr")
PostShiba.Emails.list_bulk(client, reference: "invites-2026-11-28")
PostShiba.Emails.get_bulk(client, "bLkSnD")
```

### Clusters

```elixir
PostShiba.Clusters.list(client)
PostShiba.Clusters.get(client, "NmQpXr")
PostShiba.Clusters.create(client, %{"cluster" => %{"name" => "edge", "size" => "small", "region" => "manual", "plan" => "nano"}})
PostShiba.Clusters.update(client, "NmQpXr", %{"cluster" => %{"plan" => "small"}})
PostShiba.Clusters.suspend(client, "NmQpXr")
PostShiba.Clusters.resume(client, "NmQpXr")
PostShiba.Clusters.delete(client, "NmQpXr")
PostShiba.Clusters.boost(client, "NmQpXr", %{"sku" => "small_to_large"})
PostShiba.Clusters.extend_boost(client, "NmQpXr", %{"idempotency_key" => "extend-1"})
PostShiba.Clusters.cancel_boost(client, "NmQpXr")
PostShiba.Clusters.reactivate(client, "NmQpXr")
PostShiba.Clusters.set_auto_boost(client, "NmQpXr", %{"sku" => "small_to_medium", "monthly_limit" => 3})
```

### Network

```elixir
PostShiba.Network.list(client)
PostShiba.Network.create(client, %{"ip_address_id" => "IpQwEr", "cluster_id" => "NmQpXr"})
PostShiba.Network.assign(client, %{"ip_address_id" => "IpQwEr", "cluster_id" => "NmQpXr"})
PostShiba.Network.unassign(client, %{"ip_address_id" => "IpQwEr", "cluster_id" => "NmQpXr"})
PostShiba.Network.switch(client, %{"ip_address_id" => "IpQwEr", "cluster_id" => "NmQpXr"})
PostShiba.Network.release(client, %{"ip_address_id" => "IpQwEr"})
PostShiba.Network.warmup(client, %{"ip_address_id" => "IpQwEr", "warmup_mode" => "slow"})
```

### IP pools

```elixir
PostShiba.IpPools.list(client, classification: "bulk")
PostShiba.IpPools.get(client, "PoOlIp")
PostShiba.IpPools.create(client, %{"name" => "site_123", "classification" => "bulk", "warmup_overflow" => true})
PostShiba.IpPools.update(client, "PoOlIp", %{"name" => "site_123_bulk", "warmup_overflow" => false})
PostShiba.IpPools.delete(client, "PoOlIp")
PostShiba.IpPools.add_ip(client, "PoOlIp", %{"ip_address_id" => "IpQwEr", "weight" => 100})
PostShiba.IpPools.remove_ip(client, "PoOlIp", %{"ip_address_id" => "IpQwEr"})
PostShiba.IpPools.attach(client, "PoOlIp", %{"cluster_id" => "NmQpXr"})
PostShiba.IpPools.detach(client, "PoOlIp", %{"cluster_id" => "NmQpXr"})
```

### Sending domains

```elixir
PostShiba.SendingDomains.list(client)
PostShiba.SendingDomains.get(client, "HsVtYk")
PostShiba.SendingDomains.create(client, %{"sending_domain" => %{"name" => "mail.example.com", "tenant_id" => "WbLcFd"}})
PostShiba.SendingDomains.update(client, "HsVtYk", %{"sending_domain" => %{"dkim_selector" => "s1", "dkim_manual" => true}})
PostShiba.SendingDomains.refresh(client, "HsVtYk")
PostShiba.SendingDomains.verify(client, "HsVtYk")
PostShiba.SendingDomains.suspend(client, "HsVtYk")
PostShiba.SendingDomains.resume(client, "HsVtYk")
PostShiba.SendingDomains.make_primary(client, "HsVtYk")
PostShiba.SendingDomains.delete(client, "HsVtYk")
PostShiba.SendingDomains.flush_queue(client, "HsVtYk")
PostShiba.SendingDomains.move(client, "HsVtYk", %{"sending_domain" => %{"tenant_id" => "WbLcFd"}})
PostShiba.SendingDomains.can_i_send_this(client, "HsVtYk")
PostShiba.SendingDomains.can_i_send_this_result(client, "HsVtYk", token)
```

### Tenants

```elixir
PostShiba.Tenants.list(client)
PostShiba.Tenants.get(client, "WbLcFd")
PostShiba.Tenants.create(client, %{"tenant" => %{"name" => "Acme Florist"}})
PostShiba.Tenants.update(client, "WbLcFd", %{"tenant" => %{"suppress_hard_bounces" => false}})
PostShiba.Tenants.suspend(client, "WbLcFd")
PostShiba.Tenants.resume(client, "WbLcFd")
PostShiba.Tenants.delete(client, "WbLcFd")
```

### Inboxes

```elixir
PostShiba.Inboxes.list(client)
PostShiba.Inboxes.get(client, "PqRzMn")
PostShiba.Inboxes.create(client, %{
  "inbox" => %{
    "name" => "agent",
    "webhook_url" => "https://hooks.example.com/mail",
    "host" => "inbound.example.com",
    "forward_to" => "you@example.com"
  }
})
PostShiba.Inboxes.update(client, "PqRzMn", %{"inbox" => %{"webhook_format" => "json"}})
PostShiba.Inboxes.verify(client, "PqRzMn")
PostShiba.Inboxes.delete(client, "PqRzMn")
```

### Messages

```elixir
PostShiba.Messages.list(client, "PqRzMn")
PostShiba.Messages.get(client, "PqRzMn", "GxTyVu")
PostShiba.Messages.download_attachment(client, "PqRzMn", "GxTyVu", 1)
```

### Outbound messages

```elixir
PostShiba.OutboundMessages.list(client, q: "ada@example.com", limit: 25)
PostShiba.OutboundMessages.get(client, "OuTbMs")
PostShiba.OutboundMessages.raw(client, "OuTbMs")
PostShiba.OutboundMessages.download_attachment(client, "OuTbMs", 1)
PostShiba.OutboundRetention.get(client)
PostShiba.OutboundRetention.update(client, %{"team" => %{"outbound_retention_days" => 45}})
```

`raw` returns the `message/rfc822` source as a string. Attachments are 1-based.

### DKIM signing

```elixir
PostShiba.DkimSigning.get(client)
PostShiba.DkimSigning.update(client, %{"team" => %{"sign_with_primary_domain" => false}})
```

### Recipients, analytics, and status

```elixir
PostShiba.Recipients.get(client, "dest@example.com")
PostShiba.Analytics.get(client, since: "2026-09-15T12:00:00Z", dimension: "mx_provider", compare: true)
PostShiba.Status.get(client)
```

Analytics takes `since`, `until`, `dimension`, `min_processed`, `compare`, `compare_since`, and `compare_until`. Only the ones you pass are sent.

### Planned sends

```elixir
PostShiba.PlannedSends.list(client)
PostShiba.PlannedSends.get(client, "PlAnSd")
PostShiba.PlannedSends.create(client, %{
  "planned_send" => %{"cluster_id" => "NmQpXr", "volume_per_hour" => 500, "scheduled_for" => "2026-09-21T09:00:00Z"}
})
PostShiba.PlannedSends.cancel(client, "PlAnSd")
```

### Support tickets

```elixir
PostShiba.SupportTickets.list(client, all: true)
PostShiba.SupportTickets.get(client, "SuPtKt")
PostShiba.SupportTickets.create(client, %{
  "support_ticket" => %{"subject" => "Forwarded mail bounces", "category" => "receiving", "body" => "..."}
})
PostShiba.SupportTickets.reply(client, "SuPtKt", %{"support_ticket_message" => %{"body" => "It still bounces."}})
```

### Events

```elixir
PostShiba.Events.list_team(client)
PostShiba.Events.list(client, "NmQpXr")
PostShiba.Events.get(client, "JkLmNp")
```

### SMTP credentials

```elixir
PostShiba.SmtpCredentials.create(client, "NmQpXr", %{"smtp_credential" => %{"tenant_id" => "WbLcFd"}})
PostShiba.SmtpCredentials.enable(client, "NmQpXr", "RvWsXq")
PostShiba.SmtpCredentials.delete(client, "NmQpXr", "RvWsXq")
```

The password is present on create only.

### Webhooks

```elixir
PostShiba.Webhooks.list(client)
PostShiba.Webhooks.get(client, "CdFgHj")
PostShiba.Webhooks.create(client, %{
  "webhook_endpoint" => %{
    "url" => "https://hooks.example.com/capsule",
    "event_types" => ["delivered", "bounce"],
    "cluster_id" => "NmQpXr"
  }
})
PostShiba.Webhooks.update(client, "CdFgHj", %{
  "webhook_endpoint" => %{"enabled" => false, "event_types" => ["delivered", "bounce"]}
})
PostShiba.Webhooks.send_test(client, "CdFgHj")
PostShiba.Webhooks.delete(client, "CdFgHj")
```

The secret is present on get and create. It is omitted on list and update.

### Templates

```elixir
PostShiba.Templates.list(client)
PostShiba.Templates.get(client, "welcome")
PostShiba.Templates.create(client, %{
  "email_template" => %{
    "name" => "Welcome",
    "alias" => "welcome",
    "subject" => "Hi {{ name }}",
    "html" => "<p>Hi {{ name }}</p>"
  }
})
PostShiba.Templates.update(client, "TpLmQr", %{"email_template" => %{"subject" => "Welcome, {{ name }}"}})
PostShiba.Templates.publish(client, "TpLmQr")
PostShiba.Templates.duplicate(client, "TpLmQr")
PostShiba.Templates.delete(client, "TpLmQr")
```

Send uses the published snapshot. `get` and member routes accept the public id or the alias.

### Suppressions

```elixir
PostShiba.Suppressions.list(client)
PostShiba.Suppressions.create(client, %{"suppression" => %{"email" => "blocked@example.com", "tenant_id" => "WbLcFd"}})
PostShiba.Suppressions.import(client, %{"emails" => ["blocked@example.com", "old@example.com"], "tenant_id" => "WbLcFd"})
PostShiba.Suppressions.bulk_delete(client, %{"emails" => ["blocked@example.com"], "tenant_id" => "WbLcFd"})
PostShiba.Suppressions.delete(client, "YtReWq")
```

### Firewall

```elixir
PostShiba.Firewall.get(client)
PostShiba.Firewall.update(client, %{"firewall" => %{"enabled_checks" => ["temp_providers", "plus_addressing"]}})
PostShiba.Firewall.add_entry(client, %{"firewall_entry" => %{"list" => "deny", "value" => "mailinator.com"}})
PostShiba.Firewall.delete_entry(client, "BnMkLo")
```

### ShieldShiba sites

```elixir
PostShiba.ShieldSites.list(client)
PostShiba.ShieldSites.get(client, "ShLdSt")
PostShiba.ShieldSites.create(client, %{"shield_site" => %{"name" => "Signup", "allowed_hostnames" => "acme.com, app.acme.com"}})
PostShiba.ShieldSites.update(client, "ShLdSt", %{"shield_site" => %{"block_free_email" => true}})
PostShiba.ShieldSites.rotate_secret(client, "ShLdSt")
PostShiba.ShieldSites.delete(client, "ShLdSt")
```

## Verify webhooks

HMAC-SHA256 of `{timestamp}.{rawBody}` compared to `X-Capsule-Signature`. A `sha256=` prefix is stripped.

```elixir
PostShiba.Webhooks.verify(raw_body, timestamp, signature, secret)
```

## Errors and throttling

Non-2xx responses raise `%PostShiba.Error{}` with `error`, `field`, and `message`.

```elixir
try do
  PostShiba.Emails.send(client, body)
rescue
  error in [PostShiba.Error] ->
    IO.inspect({error.field, error.message})
end
```

A `429` response with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour. The Swoosh adapter does not delay for you. In a queued job, catch `%PostShiba.Error{}` and check `error.error == "throttled"` before sending again.

A team-scoped call without `team_id` raises. The client does not read a team id from `Users.me`.

## Contributing

```sh
mix test
```
