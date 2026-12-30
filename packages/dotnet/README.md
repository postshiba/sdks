# PostShiba

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

.NET client for the PostShiba API.

## Installation

```xml
<ItemGroup>
  <PackageReference Include="PostShiba" Version="0.2.0" />
</ItemGroup>
```

Not on NuGet yet. Clone [postshiba/postshiba-dotnet](https://github.com/postshiba/postshiba-dotnet) and add a project reference to `src/PostShiba/PostShiba.csproj`. Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

## How It Works

`Client` sends JSON to `https://app.postshiba.com` with a Bearer token. Pass `teamId` for team-scoped routes. `GET /users/me` does not return a team id.

## Send an email

```csharp
var client = new Client(apiKey, teamId: "KjkAJW");

await client.Emails.SendAsync(new Dictionary<string, object?>
{
	["from"] = "hello@mail.example.com",
	["to"] = new[] { "you@example.com" },
	["subject"] = "Hi",
	["text"] = "hello"
});
```

Pass a cluster id to pin `X-Capsule-Cluster-Id`. Omit it and the header is not sent.

```csharp
await client.Emails.SendAsync(body, clusterId: "NmQpXr");
```

Send a published template. `Emails.SendAsync` posts the same opaque body. There is no `SendTemplateAsync`.

```csharp
await client.Emails.SendAsync(new Dictionary<string, object?>
{
	["to"] = new[] { "you@example.com" },
	["template"] = new Dictionary<string, object?>
	{
		["id"] = "welcome",
		["variables"] = new Dictionary<string, object?> { ["name"] = "Ada" }
	}
});
```

## Send a calendar invitation

Match the UTF-8 file's `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). Use `attachments` for downloadable `.ics` files.

```csharp
await client.Emails.SendAsync(new Dictionary<string, object?>
{
    ["from"] = "hello@mail.example.com", ["to"] = new[] { "you@example.com" },
    ["subject"] = "Team meeting", ["text"] = "Join us for the team meeting.",
    ["calendar"] = new { method = "REQUEST", content = await File.ReadAllTextAsync("invite.ics") }
});
```

## Send in bulk

Send up to 1,000 `messages` in one request. Each message has `to`, an optional `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values. Bulk sends take no idempotency key: set `reference` and check `ListBulkAsync` before retrying a request that timed out.

```csharp
await client.Emails.SendBulkAsync(new Dictionary<string, object?>
{
	["from"] = "Party <hello@mail.example.com>",
	["subject"] = "{{ name }}, you're invited",
	["html"] = "<p>RSVP at {{ rsvp_url }}</p>",
	["text"] = "RSVP at {{ rsvp_url }}",
	["reply_to"] = "rsvp+{{ guest_id }}@inbox.example.com",
	["headers"] = new Dictionary<string, object?>
	{
		["List-Unsubscribe"] = "<{{ unsubscribe_url }}>",
		["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"
	},
	["unique_args"] = new Dictionary<string, object?> { ["event_id"] = "evt_1" },
	["reference"] = "invites-2026-11-28",
	["messages"] = new[]
	{
		new Dictionary<string, object?>
		{
			["to"] = "ada@example.com",
			["name"] = "Ada",
			["variables"] = new Dictionary<string, object?>
			{
				["guest_id"] = "g1",
				["rsvp_url"] = "https://example.com/r/g1",
				["unsubscribe_url"] = "https://example.com/u/g1"
			},
			["unique_args"] = new Dictionary<string, object?> { ["invite_id"] = "inv_1" }
		}
	}
}, clusterId: "NmQpXr");

await client.Emails.ListBulkAsync(reference: "invites-2026-11-28");
await client.Emails.GetBulkAsync("bLkSnD");
```

## API

```csharp
var client = new Client(apiKey, baseUrl: null, teamId: "KjkAJW", httpClient: http);

await client.Users.MeAsync();

await client.Emails.SendOnClusterAsync("NmQpXr", body, idempotencyKey: "idem-1", sandbox: true);

await client.Clusters.ListAsync();
await client.Clusters.GetAsync("NmQpXr");
await client.Clusters.CreateAsync(body);
await client.Clusters.UpdateAsync("NmQpXr", body);
await client.Clusters.SuspendAsync("NmQpXr");
await client.Clusters.ResumeAsync("NmQpXr");
await client.Clusters.DeleteAsync("NmQpXr");
await client.Clusters.BoostAsync("NmQpXr", new Dictionary<string, object?> { ["sku"] = "small_to_large" });
await client.Clusters.ExtendBoostAsync("NmQpXr", new Dictionary<string, object?> { ["idempotency_key"] = "extend-1" });
await client.Clusters.CancelBoostAsync("NmQpXr");
await client.Clusters.ReactivateAsync("NmQpXr");
await client.Clusters.SetAutoBoostAsync("NmQpXr", body);

await client.Network.ListAsync();
await client.Network.CreateAsync(new Dictionary<string, object?> { ["ip_address_id"] = "IpQwEr", ["cluster_id"] = "NmQpXr" });
await client.Network.AssignAsync(new Dictionary<string, object?> { ["ip_address_id"] = "IpQwEr", ["cluster_id"] = "NmQpXr" });
await client.Network.UnassignAsync(new Dictionary<string, object?> { ["ip_address_id"] = "IpQwEr", ["cluster_id"] = "NmQpXr" });
await client.Network.SwitchAsync(new Dictionary<string, object?> { ["ip_address_id"] = "IpQwEr", ["cluster_id"] = "NmQpXr" });
await client.Network.ReleaseAsync(new Dictionary<string, object?> { ["ip_address_id"] = "IpQwEr" });
await client.Network.WarmupAsync(body);

await client.IpPools.ListAsync(classification: "bulk");
await client.IpPools.GetAsync("PoOlIp");
await client.IpPools.CreateAsync(body);
await client.IpPools.UpdateAsync("PoOlIp", body);
await client.IpPools.DeleteAsync("PoOlIp");
await client.IpPools.AddIpAsync("PoOlIp", body);
await client.IpPools.RemoveIpAsync("PoOlIp", body);
await client.IpPools.AttachAsync("PoOlIp", body);
await client.IpPools.DetachAsync("PoOlIp", body);

await client.SendingDomains.ListAsync();
await client.SendingDomains.GetAsync("HsVtYk");
await client.SendingDomains.CreateAsync(body);
await client.SendingDomains.UpdateAsync("HsVtYk", new Dictionary<string, object?>
{
	["sending_domain"] = new Dictionary<string, object?> { ["dkim_selector"] = "s1", ["dkim_manual"] = true }
});
await client.SendingDomains.RefreshAsync("HsVtYk");
await client.SendingDomains.VerifyAsync("HsVtYk");
await client.SendingDomains.SuspendAsync("HsVtYk");
await client.SendingDomains.ResumeAsync("HsVtYk");
await client.SendingDomains.MakePrimaryAsync("HsVtYk");
await client.SendingDomains.DeleteAsync("HsVtYk");
await client.SendingDomains.FlushQueueAsync("HsVtYk");
await client.SendingDomains.MoveAsync("HsVtYk", body);
var check = await client.SendingDomains.CanISendThisAsync("HsVtYk");
await client.SendingDomains.CanISendThisResultAsync("HsVtYk", check.GetProperty("token").GetString()!);

await client.Tenants.ListAsync();
await client.Tenants.GetAsync("WbLcFd");
await client.Tenants.CreateAsync(body);
await client.Tenants.DeleteAsync("WbLcFd");
await client.Tenants.UpdateAsync("WbLcFd", body);
await client.Tenants.SuspendAsync("WbLcFd");
await client.Tenants.ResumeAsync("WbLcFd");

await client.Inboxes.ListAsync();
await client.Inboxes.GetAsync("PqRzMn");
await client.Inboxes.CreateAsync(new Dictionary<string, object?>
{
	["inbox"] = new Dictionary<string, object?>
	{
		["name"] = "agent",
		["webhook_url"] = "https://hooks.example.com/mail",
		["host"] = "inbound.example.com",
		["forward_to"] = "you@example.com"
	}
});
await client.Inboxes.VerifyAsync("PqRzMn");
await client.Inboxes.DeleteAsync("PqRzMn");
await client.Inboxes.UpdateAsync("PqRzMn", body);

await client.Messages.ListAsync("PqRzMn");
await client.Messages.GetAsync("PqRzMn", "GxTyVu");
await client.Messages.DownloadAttachmentAsync("PqRzMn", "GxTyVu", 1);

await client.OutboundMessages.ListAsync(q: "receipt", before: "OuTbMs", limit: 25);
await client.OutboundMessages.GetAsync("OuTbMs");
string raw = await client.OutboundMessages.RawAsync("OuTbMs");
byte[] file = await client.OutboundMessages.DownloadAttachmentAsync("OuTbMs", 1);

await client.OutboundRetention.GetAsync();
await client.OutboundRetention.UpdateAsync(body);

await client.DkimSigning.GetAsync();
await client.DkimSigning.UpdateAsync(body);

await client.Recipients.GetAsync("dest@example.com");
await client.Analytics.GetAsync(since: "2026-09-15T12:00:00Z", dimension: "mx_provider", compare: true);
await client.Status.GetAsync();

await client.PlannedSends.ListAsync();
await client.PlannedSends.GetAsync("PlAnSd");
await client.PlannedSends.CreateAsync(body);
await client.PlannedSends.CancelAsync("PlAnSd");

await client.SupportTickets.ListAsync(all: true);
await client.SupportTickets.GetAsync("SuPtKt");
await client.SupportTickets.CreateAsync(body);
await client.SupportTickets.ReplyAsync("SuPtKt", body);

await client.Events.ListTeamAsync();
await client.Events.ListAsync("NmQpXr");
await client.Events.GetAsync("JkLmNp");

await client.SmtpCredentials.CreateAsync("NmQpXr", body);
await client.SmtpCredentials.DeleteAsync("NmQpXr", "RvWsXq");
await client.SmtpCredentials.EnableAsync("NmQpXr", "RvWsXq");

await client.Webhooks.ListAsync();
await client.Webhooks.GetAsync("CdFgHj");
await client.Webhooks.CreateAsync(body);
await client.Webhooks.UpdateAsync("CdFgHj", body);
await client.Webhooks.DeleteAsync("CdFgHj");
await client.Webhooks.SendTestAsync("CdFgHj");

await client.Templates.ListAsync();
await client.Templates.GetAsync("welcome");
await client.Templates.CreateAsync(new Dictionary<string, object?>
{
	["email_template"] = new Dictionary<string, object?>
	{
		["name"] = "Welcome",
		["alias"] = "welcome",
		["subject"] = "Hi {{ name }}",
		["html"] = "<p>Hi {{ name }}</p>"
	}
});
await client.Templates.UpdateAsync("TpLmQr", new Dictionary<string, object?>
{
	["email_template"] = new Dictionary<string, object?> { ["subject"] = "Welcome, {{ name }}" }
});
await client.Templates.PublishAsync("TpLmQr");
await client.Templates.DuplicateAsync("TpLmQr");
await client.Templates.DeleteAsync("TpLmQr");

await client.Suppressions.ListAsync();
await client.Suppressions.CreateAsync(body);
await client.Suppressions.ImportAsync(new Dictionary<string, object?>
{
	["emails"] = new[] { "blocked@example.com", "old@example.com" },
	["tenant_id"] = "WbLcFd"
});
await client.Suppressions.DeleteAsync("YtReWq");
await client.Suppressions.BulkDeleteAsync(body);

await client.Firewall.GetAsync();
await client.Firewall.UpdateAsync(body);
await client.Firewall.AddEntryAsync(body);
await client.Firewall.DeleteEntryAsync("BnMkLo");

await client.ShieldSites.ListAsync();
await client.ShieldSites.GetAsync("ShLdSt");
await client.ShieldSites.CreateAsync(body);
await client.ShieldSites.UpdateAsync("ShLdSt", body);
await client.ShieldSites.RotateSecretAsync("ShLdSt");
await client.ShieldSites.DeleteAsync("ShLdSt");
```

Send uses the published snapshot. `GetAsync` and member routes accept the public id or the alias.

## Verify webhooks

```csharp
var ok = Webhooks.Verify(secret, timestamp, signature, rawBody);
```

HMAC-SHA256 of `{timestamp}.{rawBody}` compared to `X-Capsule-Signature` after a `sha256=` prefix is stripped.

## Errors and throttling

Non-2xx responses throw `ApiException` with `Error`, `Field`, and `Message`.

A `429` response with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour. The client does not delay for you. In a queued job, catch `ApiException` and check `e.Error == "throttled"` before sending again.

## Contributing

```sh
dotnet test --nologo
```
