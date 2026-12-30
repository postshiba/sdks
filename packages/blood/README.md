# PostShiba for Blood

> [!WARNING]
> Experimental. Blood 0.0.19 uses [unaudited TLS and cryptography](https://github.com/anomalyco/blood/tree/v0.0.19/pkg/http). Keep production API keys and webhook secrets out of this client.

## Install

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

## Try a send offline

Add this test to your app and run `blood test`. The stub answers the request locally.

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

## Call the API

Supply `http.Client` from your app. For a network request, use `http.ClientFetch(http.ClientFetchConfig.default())` with a test token. The client defaults to `https://app.postshiba.com`. Set `client.base_url` to override it.

Use `?` to propagate failures. `postshiba.ApiError` carries `status`, `error`, `field`, and `message` for non-2xx responses. A `429` with `throttled` means the cluster reached its hourly limit. The client never retries a send.

Pass a JSON object as a string, or use `std.json.encode` on a typed value. JSON responses and raw email are strings. Attachments are `Vec<u8>`. See [all methods](operations.blood) and the [request examples](https://github.com/postshiba/sdks/tree/main/fixtures/catalog).

- `client.emails_send(body, "NmQpXr")` selects a cluster by header. Omit the second argument to let PostShiba choose.
- Set `client.team_id = "KjkAJW"` before a team request. For a sandbox send, include `"sandbox": true` in the body and call `client.emails_send_on_cluster("NmQpXr", body, "your-idempotency-key")`.
- For bulk sends, set `reference` in the body. After a timeout, check `client.emails_list_bulk(.Some(reference))` before you retry.

## Calendar invitations

Pass `calendar` in the JSON string sent to `client.emails_send`. Use UTF-8 iCalendar text with a matching `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). Try the [complete invitation and file example](https://github.com/postshiba/sdks/blob/main/fixtures/catalog/email_send_request.json) with the offline stub above.

## Verify a webhook

Pass the original request body before you parse JSON. `verify` checks the HMAC signature. Check timestamp freshness separately.

```blood
let event = postshiba.Webhook { timestamp: timestamp, raw_body: body, signature: signature }
let valid = event.verify(secret)
```

## Run the contract tests

In [postshiba/sdks](https://github.com/postshiba/sdks), run `sh packages/blood/test`. The tests read the shared fixtures and stub HTTP. After a contract change, run `python3 packages/blood/generate.py` to refresh the methods and route tests.
