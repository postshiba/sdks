# Send and receive emails with Blood Lang and PostShiba

Use the [PostShiba](https://postshiba.com/) email API to send transactional emails from [Blood](https://blood-lang.org/). The SDK also lets you receive inbound email, download attachments, and verify webhook signatures.

> [!WARNING]
> Experimental. Blood 0.0.19 uses [unaudited TLS and cryptography](https://github.com/anomalyco/blood/tree/v0.0.19/pkg/http). Keep production API keys and webhook secrets out of this client.

## Install the PostShiba SDK for Blood

Use [Blood 0.0.19](https://github.com/anomalyco/blood/releases/tag/v0.0.19). Add these entries to your `package.blood`. If you use a workspace, put `grants` in `workspace.blood`.

```blood
deps: [
    Dep { name: "postshiba", source: .Git { url: "https://github.com/postshiba/sdks.git", branch: "main", path: "packages/blood" }, caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }
    Dep { name: "http", source: .Blood, caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }
]
grants: [
    Grant { via: ["http", "schedule"], caps: [.Clock] }
    Grant { via: ["http", "tls"], caps: [.Fs] }
    Grant { via: ["http", "tls.io"], caps: [.Fs, .Net] }
]
```

Blood requires both dependencies to declare the capabilities that `http` uses. Run `blood pkg lock` and commit `package.lock` to pin the dependencies.

## Send a plain text email in Blood

Add this test to your app and run `blood test`. The local HTTP stub returns `queued: true` when the SDK posts to `/api/v1/emails`. No email leaves your machine.

```blood
test "send offline" {
    let client = postshiba.PostShiba.new("test-token")
    let route = http.StubRoute.text(.Post, .Exact { path: "/api/v1/emails" }, 200, "{\"queued\":true}")
    provide { http.Client.Stub(http.ClientStubConfig.empty().with_route(move route)) } {
        let body = "{\"from\":\"hello@mail.example.com\",\"to\":[\"you@example.com\"],\"subject\":\"PostShiba test\",\"text\":\"hello from PostShiba\"}"
        assert (client.emails_send(body) ?? "") == "{\"queued\":true}"
    }
}
```

## Send a sandbox email with the PostShiba API

Set `POSTSHIBA_API_KEY`, `POSTSHIBA_TEAM_ID`, and `POSTSHIBA_CLUSTER_ID` in your server's environment. Use a test token and a sender on your verified domain. This example calls PostShiba with `"sandbox": true` so the message stays out of the delivery queue.

```blood
pub fn main() -> u8 {
    provide { std.sys.Host } {
        let token = std.sys.Env.var("POSTSHIBA_API_KEY") ?? ""
        let team = std.sys.Env.var("POSTSHIBA_TEAM_ID") ?? ""
        let cluster = std.sys.Env.var("POSTSHIBA_CLUSTER_ID") ?? ""
        if token.is_empty() || team.is_empty() || cluster.is_empty() { return 1 }
        let client = postshiba.PostShiba.new(token)
        client.team_id = team
        let body = "{\"from\":\"hello@mail.example.com\",\"to\":[\"you@example.com\"],\"subject\":\"Sandbox test\",\"text\":\"Hello from Blood\",\"sandbox\":true}"
        provide { http.DnsLookup, http.ClientFetch(http.ClientFetchConfig.default()) } {
            let result: Option<str> = try client.emails_send_on_cluster(cluster, body)
            let .Some(reply) = result else { return 1 }
            if std.json.Cursor.new(reply).bool_or("queued", true) ?? true { 1 } else { 0 }
        }
    }
}
```

Exit status 0 means PostShiba returned `queued: false`. The client defaults to `https://app.postshiba.com`. Set `client.base_url` to override it.

## Handle email API errors and retries

Use `?` to propagate failures. `postshiba.ApiError` carries `status`, `error`, `field`, and `message` for non-2xx responses. A `429` with `throttled` means the cluster reached its hourly limit. The client never retries a send.

Pass a JSON object as a string, or use `std.json.encode` on a typed value. JSON responses and raw email are strings. Attachments are `Vec<u8>`. See [all methods](operations.blood) and the [request examples](https://github.com/postshiba/sdks/tree/main/fixtures/catalog).

- `client.emails_send(body, "NmQpXr")` selects a cluster by header. Omit the second argument to let PostShiba choose.
- Set `client.team_id = "KjkAJW"` before a team request. For a sandbox send, include `"sandbox": true` in the body and call `client.emails_send_on_cluster("NmQpXr", body, "your-idempotency-key")`.
- For bulk sends, set `reference` in the body. After a timeout, check `client.emails_list_bulk(.Some(reference))` before you retry.

## Receive inbound email and verify webhooks

Use `client.messages_list(inbox_id)` to list inbound messages, then `client.messages_get(inbox_id, id)` to read one. To download the first attachment as bytes, call `client.messages_download_attachment(inbox_id, id, 1)`.

Pass the original request body before you parse JSON. `verify` checks the HMAC signature. Check timestamp freshness separately.

```blood
let event = postshiba.Webhook { timestamp: timestamp, raw_body: body, signature: signature }
let valid = event.verify(secret)
```

## Run the contract tests

In [postshiba/sdks](https://github.com/postshiba/sdks), run `sh packages/blood/test`. The tests read the shared fixtures and stub HTTP. After a contract change, run `python3 packages/blood/generate.py` to refresh the methods and route tests.
