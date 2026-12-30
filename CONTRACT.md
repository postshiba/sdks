# PostShiba SDK contract

Language packages implement this file. Do not edit `CONTRACT.md`, `fixtures/`, the root `README.md`, `LICENSE`, or `script/test`.

Default base URL: `https://app.postshiba.com`.
Auth: `Authorization: Bearer <apiKey>`.
API prefix: `/api/v1`.
JSON only. No `provision!`.

Constructor: `PostShiba(apiKey, { baseUrl?, teamId? })`.
`teamId` is required for every team-scoped path. `GET /users/me` does not return a team id. Raise if it is missing. Do not guess.

Public Capsule resource ids are strings (letters-only Hashids). Interpolate them into paths as-is. URL-encode only when a character needs it. Do not coerce an id to an integer. `emails.send` / `send_email` sets `X-Capsule-Cluster-Id` to the obfuscated cluster id string. Keep the existing option names (`clusterId`, `cluster_id`). Typed packages take `string` for team, cluster, tenant, domain, inbox, credential, webhook, message, suppression, template, sending IP, IP pool, outbound message, planned send, support ticket, ShieldShiba site, and bulk send ids. Do not advertise sending raw integers.

Ids used in fixtures and tests:

- user `UsErKj`
- team `KjkAJW`
- cluster `NmQpXr`
- sending domain `HsVtYk`
- tenant `WbLcFd`
- inbox `PqRzMn`
- inbound message `GxTyVu`
- event `JkLmNp`
- SMTP credential `RvWsXq`
- suppression `YtReWq`
- firewall entry `BnMkLo`
- webhook `CdFgHj`
- email template `TpLmQr`
- sending IP `IpQwEr`
- IP pool `PoOlIp`
- outbound message `OuTbMs`
- planned send `PlAnSd`
- support ticket `SuPtKt`
- ShieldShiba site `ShLdSt`
- bulk send `bLkSnD`

## Errors

Non-2xx responses raise a typed error with `error`, `field`, and `message` from `{error, field, message}`.
Do not swallow HTTP failures.
A `429` body with `error` `throttled` is the cluster hourly send limit. Immediate retries hit the same cap.
Never expose `dkim_private_key` or `provider_resources`.
`webhook_secret` and SMTP `password` only when the API returns them (create/show).

## Webhook verify

HMAC-SHA256 of `{timestamp}.{rawBody}` compared to `X-Capsule-Signature` after stripping a `sha256=` prefix.
Use a constant-time compare.
Fixture: `fixtures/catalog/webhook_verify.json`.

## Calendar invitations

`emails.send` and `emails.sendOnCluster` accept one optional `calendar` object.
Send `content` as UTF-8 iCalendar text and `method` as `REQUEST`, `CANCEL` or `REPLY`,
matching the VCALENDAR `METHOD`. Keep ordinary `.ics` files in `attachments`.
Bulk sends do not support calendar bodies.

## Operations

Load request and response bodies from `fixtures/catalog/<file>.json`. Do not invent payloads.

| Method | Name | HTTP | Path | Request fixture | Response fixture |
| --- | --- | --- | --- | --- | --- |
| `users.me` | | GET | `/api/v1/users/me` | | `whoami` |
| `emails.send` | | POST | `/api/v1/emails` | `email_send_request` | `email_send_response` |
| `emails.sendOnCluster` | | POST | `/api/v1/teams/:teamId/clusters/:clusterId/sends` | `email_send_request` plus `sandbox` | `email_sandbox_response` |
| `clusters.list` | | GET | `/api/v1/teams/:teamId/clusters` | | `[cluster]` |
| `clusters.get` | | GET | `/api/v1/clusters/:id` | | `cluster` |
| `clusters.create` | | POST | `/api/v1/teams/:teamId/clusters` | `cluster_create_request` | `cluster` |
| `clusters.update` | | PATCH | `/api/v1/clusters/:id` | `cluster_update_request` | `cluster_updated` |
| `clusters.suspend` | | POST | `/api/v1/clusters/:id/suspend` | | `cluster_suspended` |
| `clusters.resume` | | POST | `/api/v1/clusters/:id/resume` | | `cluster` |
| `clusters.delete` | | DELETE | `/api/v1/clusters/:id` | | `cluster_deprovisioned` |
| `clusters.boost` | | POST | `/api/v1/clusters/:id/boost` | `cluster_boost_request` | `cluster_boosted` |
| `clusters.extendBoost` | | POST | `/api/v1/clusters/:id/extend_boost` | `cluster_extend_boost_request` | `cluster_boosted` |
| `clusters.cancelBoost` | | POST | `/api/v1/clusters/:id/cancel_boost` | | `cluster` |
| `network.list` | | GET | `/api/v1/teams/:teamId/network` | | `[network]` |
| `network.create` | | POST | `/api/v1/teams/:teamId/network` | `network_create_request` | `network_assigned` |
| `network.assign` | | POST | `/api/v1/teams/:teamId/network/assign` | `network_create_request` | `network_dedicated` |
| `network.unassign` | | POST | `/api/v1/teams/:teamId/network/unassign` | `network_create_request` | `network` |
| `network.switch` | | POST | `/api/v1/teams/:teamId/network/switch` | `network_create_request` | `network_assigned` |
| `network.release` | | POST | `/api/v1/teams/:teamId/network/release` | `network_release_request` | `network_released` |
| `sendingDomains.list` | | GET | `/api/v1/teams/:teamId/sending_domains` | | `[sending_domain]` |
| `sendingDomains.get` | | GET | `/api/v1/sending_domains/:id` | | `sending_domain` |
| `sendingDomains.create` | | POST | `/api/v1/teams/:teamId/sending_domains` | `sending_domain_create_request` | `sending_domain` |
| `sendingDomains.update` | | PATCH | `/api/v1/sending_domains/:id` | `sending_domain_update_request` | `sending_domain_updated` |
| `sendingDomains.refresh` | | POST | `/api/v1/sending_domains/:id/refresh` | | `sending_domain` |
| `sendingDomains.verify` | | POST | `/api/v1/sending_domains/:id/verify` | | `sending_domain` |
| `sendingDomains.suspend` | | POST | `/api/v1/sending_domains/:id/suspend` | | `sending_domain_suspended` |
| `sendingDomains.resume` | | POST | `/api/v1/sending_domains/:id/resume` | | `sending_domain` |
| `sendingDomains.makePrimary` | | POST | `/api/v1/sending_domains/:id/make_primary` | | `sending_domain_primary` |
| `sendingDomains.delete` | | DELETE | `/api/v1/sending_domains/:id` | | empty object |
| `tenants.list` | | GET | `/api/v1/teams/:teamId/tenants` | | `[tenant]` |
| `tenants.get` | | GET | `/api/v1/tenants/:id` | | `tenant` |
| `tenants.create` | | POST | `/api/v1/teams/:teamId/tenants` | `tenant_create_request` | `tenant` |
| `tenants.delete` | | DELETE | `/api/v1/tenants/:id` | | empty object |
| `inboxes.list` | | GET | `/api/v1/teams/:teamId/inboxes` | | `[inbox_index]` |
| `inboxes.get` | | GET | `/api/v1/inboxes/:id` | | `inbox` |
| `inboxes.create` | | POST | `/api/v1/teams/:teamId/inboxes` | `inbox_create_request` | `inbox` |
| `inboxes.verify` | | POST | `/api/v1/inboxes/:id/verify` | | `inbox_index` |
| `inboxes.delete` | | DELETE | `/api/v1/inboxes/:id` | | `inbox_index` |
| `messages.list` | | GET | `/api/v1/inboxes/:inboxId/inbound_messages` | | `[message]` |
| `messages.get` | | GET | `/api/v1/inboxes/:inboxId/inbound_messages/:id` | | `message_show` |
| `messages.update` | | PATCH | `/api/v1/inboxes/:inboxId/inbound_messages/:id` | `message_update_request` | `message_show` |
| `messages.downloadAttachment` | | GET | `/api/v1/inboxes/:inboxId/inbound_messages/:id/attachments/:index` | | binary. Index is 1-based. Example index is `1`. Tests may assert the path only |
| `events.listTeam` | | GET | `/api/v1/teams/:teamId/message_events` | | `[event]` |
| `events.list` | | GET | `/api/v1/teams/:teamId/clusters/:clusterId/message_events` | | `[event]` |
| `events.get` | | GET | `/api/v1/message_events/:id` | | `event` |
| `smtpCredentials.create` | | POST | `/api/v1/teams/:teamId/clusters/:clusterId/smtp_credentials` | `smtp_credential_create_request` | `smtp_credential_create` |
| `smtpCredentials.delete` | | DELETE | `/api/v1/teams/:teamId/clusters/:clusterId/smtp_credentials/:id` | | `smtp_credential_deleted` |
| `webhooks.list` | | GET | `/api/v1/teams/:teamId/webhook_endpoints` | | `[webhook]` |
| `webhooks.get` | | GET | `/api/v1/webhook_endpoints/:id` | | `webhook_show` |
| `webhooks.create` | | POST | `/api/v1/teams/:teamId/webhook_endpoints` | `webhook_create_request` | `webhook_show` |
| `webhooks.update` | | PATCH | `/api/v1/webhook_endpoints/:id` | `webhook_update_request` | `webhook` |
| `webhooks.delete` | | DELETE | `/api/v1/webhook_endpoints/:id` | | empty object |
| `templates.list` | | GET | `/api/v1/teams/:teamId/templates` | | `[template]` |
| `templates.get` | | GET | `/api/v1/templates/:id` | | `template` |
| `templates.create` | | POST | `/api/v1/teams/:teamId/templates` | `template_create_request` | `template` |
| `templates.update` | | PATCH | `/api/v1/templates/:id` | `template_update_request` | `template_updated` |
| `templates.publish` | | POST | `/api/v1/templates/:id/publish` | | `template` |
| `templates.duplicate` | | POST | `/api/v1/templates/:id/duplicate` | | `template_duplicated` |
| `templates.delete` | | DELETE | `/api/v1/templates/:id` | | empty object |
| `suppressions.list` | | GET | `/api/v1/teams/:teamId/suppressions` | | `[suppression]` |
| `suppressions.create` | | POST | `/api/v1/teams/:teamId/suppressions` | `suppression_create_request` | `suppression` |
| `suppressions.import` | | POST | `/api/v1/teams/:teamId/suppressions/import` | `suppression_import_request` | `suppression_import` |
| `suppressions.delete` | | DELETE | `/api/v1/suppressions/:id` | | empty object |
| `firewall.get` | | GET | `/api/v1/teams/:teamId/firewall` | | `firewall` |
| `firewall.update` | | PATCH | `/api/v1/teams/:teamId/firewall` | `firewall_update_request` | `firewall` |
| `firewall.addEntry` | | POST | `/api/v1/teams/:teamId/firewall_entries` | `firewall_entry_create_request` | `firewall_entry` |
| `firewall.deleteEntry` | | DELETE | `/api/v1/firewall_entries/:id` | | empty object |
| `emails.sendBulk` | Sends `X-Capsule-Cluster-Id` when the caller passes `clusterId`, as `emails.send` does | POST | `/api/v1/emails/bulk` | `bulk_send_request` | `bulk_send_accepted` |
| `emails.listBulk` | query `reference` | GET | `/api/v1/emails/bulk` |  | `bulk_send_list` |
| `emails.getBulk` |  | GET | `/api/v1/emails/bulk/:id` |  | `bulk_send` |
| `clusters.reactivate` |  | POST | `/api/v1/clusters/:id/reactivate` |  | `cluster_reactivated` |
| `clusters.setAutoBoost` |  | PATCH | `/api/v1/clusters/:id/auto_boost` | `cluster_auto_boost_request` | `cluster_auto_boost` |
| `network.warmup` |  | POST | `/api/v1/teams/:teamId/network/warmup` | `network_warmup_request` | `network_warmup` |
| `ipPools.list` | query `classification` | GET | `/api/v1/teams/:teamId/ip_pools` |  | `ip_pool_list` |
| `ipPools.get` |  | GET | `/api/v1/ip_pools/:id` |  | `ip_pool` |
| `ipPools.create` |  | POST | `/api/v1/teams/:teamId/ip_pools` | `ip_pool_create_request` | `ip_pool_created` |
| `ipPools.update` |  | PATCH | `/api/v1/ip_pools/:id` | `ip_pool_update_request` | `ip_pool_updated` |
| `ipPools.delete` |  | DELETE | `/api/v1/ip_pools/:id` |  | `ip_pool_deleted` |
| `ipPools.addIp` |  | POST | `/api/v1/ip_pools/:id/add_ip` | `ip_pool_add_ip_request` | `ip_pool_ip_added` |
| `ipPools.removeIp` |  | POST | `/api/v1/ip_pools/:id/remove_ip` | `ip_pool_remove_ip_request` | `ip_pool_ip_removed` |
| `ipPools.attach` |  | POST | `/api/v1/ip_pools/:id/attach` | `ip_pool_attach_request` | `ip_pool_attached` |
| `ipPools.detach` |  | POST | `/api/v1/ip_pools/:id/detach` | `ip_pool_attach_request` | `ip_pool_detached` |
| `sendingDomains.flushQueue` |  | POST | `/api/v1/sending_domains/:id/flush_queue` |  | `sending_domain_flushed` |
| `sendingDomains.move` |  | POST | `/api/v1/sending_domains/:id/move` | `sending_domain_move_request` | `sending_domain_moved` |
| `sendingDomains.canISendThis` |  | POST | `/api/v1/sending_domains/:id/can_i_send_this` |  | `can_i_send_this_started` |
| `sendingDomains.canISendThisResult` | query `token`; `token` is required | GET | `/api/v1/sending_domains/:id/can_i_send_this` |  | `can_i_send_this_ready` |
| `tenants.update` |  | PATCH | `/api/v1/tenants/:id` | `tenant_update_request` | `tenant_updated` |
| `tenants.suspend` |  | POST | `/api/v1/tenants/:id/suspend` |  | `tenant_suspended` |
| `tenants.resume` |  | POST | `/api/v1/tenants/:id/resume` |  | `tenant_resumed` |
| `inboxes.update` |  | PATCH | `/api/v1/inboxes/:id` | `inbox_update_request` | `inbox_updated` |
| `outboundMessages.list` | query `q`, `before`, `limit` | GET | `/api/v1/teams/:teamId/outbound_messages` |  | `outbound_message_list` |
| `outboundMessages.get` |  | GET | `/api/v1/outbound_messages/:id` |  | `outbound_message` |
| `outboundMessages.raw` |  | GET | `/api/v1/outbound_messages/:id/raw` |  | `message/rfc822` text. Return the body as a string |
| `outboundMessages.downloadAttachment` |  | GET | `/api/v1/outbound_messages/:id/attachments/:index` |  | binary. Index is 1-based. Example index is `1`. Tests may assert the path only |
| `outboundRetention.get` |  | GET | `/api/v1/teams/:teamId/outbound_retention` |  | `outbound_retention` |
| `outboundRetention.update` |  | PATCH | `/api/v1/teams/:teamId/outbound_retention` | `outbound_retention_update_request` | `outbound_retention_updated` |
| `dkimSigning.get` |  | GET | `/api/v1/teams/:teamId/dkim_signing` |  | `dkim_signing` |
| `dkimSigning.update` |  | PATCH | `/api/v1/teams/:teamId/dkim_signing` | `dkim_signing_update_request` | `dkim_signing_updated` |
| `recipients.get` | query `email`; `email` is required | GET | `/api/v1/teams/:teamId/recipients` |  | `recipient` |
| `analytics.get` | query `since`, `until`, `dimension`, `min_processed`, `compare`, `compare_since`, `compare_until` | GET | `/api/v1/teams/:teamId/analytics` |  | `analytics` |
| `status.get` |  | GET | `/api/v1/teams/:teamId/status` |  | `status` |
| `plannedSends.list` |  | GET | `/api/v1/teams/:teamId/planned_sends` |  | `planned_send_list` |
| `plannedSends.get` |  | GET | `/api/v1/planned_sends/:id` |  | `planned_send` |
| `plannedSends.create` |  | POST | `/api/v1/teams/:teamId/planned_sends` | `planned_send_create_request` | `planned_send_created` |
| `plannedSends.cancel` |  | DELETE | `/api/v1/planned_sends/:id` |  | `planned_send_cancelled` |
| `supportTickets.list` | query `all` | GET | `/api/v1/teams/:teamId/support_tickets` |  | `support_ticket_list` |
| `supportTickets.get` |  | GET | `/api/v1/support_tickets/:id` |  | `support_ticket` |
| `supportTickets.create` |  | POST | `/api/v1/teams/:teamId/support_tickets` | `support_ticket_create_request` | `support_ticket_created` |
| `supportTickets.reply` |  | POST | `/api/v1/support_tickets/:id/reply` | `support_ticket_reply_request` | `support_ticket_replied` |
| `smtpCredentials.enable` |  | POST | `/api/v1/teams/:teamId/clusters/:clusterId/smtp_credentials/:id/enable` |  | `smtp_credential_enabled` |
| `webhooks.sendTest` |  | POST | `/api/v1/webhook_endpoints/:id/send_test` |  | `webhook_send_test` |
| `suppressions.bulkDelete` |  | POST | `/api/v1/teams/:teamId/suppressions/bulk_delete` | `suppression_bulk_delete_request` | `suppression_bulk_delete` |
| `shieldSites.list` |  | GET | `/api/v1/teams/:teamId/shield_sites` |  | `shield_site_list` |
| `shieldSites.get` |  | GET | `/api/v1/shield_sites/:id` |  | `shield_site` |
| `shieldSites.create` |  | POST | `/api/v1/teams/:teamId/shield_sites` | `shield_site_create_request` | `shield_site_created` |
| `shieldSites.update` |  | PATCH | `/api/v1/shield_sites/:id` | `shield_site_update_request` | `shield_site_updated` |
| `shieldSites.rotateSecret` |  | POST | `/api/v1/shield_sites/:id/rotate_secret` |  | `shield_site_rotated` |
| `shieldSites.delete` |  | DELETE | `/api/v1/shield_sites/:id` |  | empty object |

`emails.sendOnCluster` also sends header `Idempotency-Key` when the caller passes one.
`emails.sendBulk` takes no `Idempotency-Key`. Callers set `reference` and check `emails.listBulk` before retrying a request that timed out.
Query parameters in the second column are optional unless marked required. Send only the ones the caller sets. Booleans go as `true` or `false`.
A response fixture whose name ends in `_list` is the whole JSON array.
`emails.send` sends request header `X-Capsule-Cluster-Id` when the caller passes a cluster id. The path stays `POST /api/v1/emails`. Omit the option and the server picks a cluster. This is not `sendOnCluster` (that stays `POST /teams/:teamId/clusters/:clusterId/sends`).
Sandbox send adds `"sandbox": true` on the JSON body. Response is `email_sandbox_response` (`queued` false).

`emails.send` and `emails.sendOnCluster` also accept `template: {id, variables}` instead of `html` and `text`. Fixture: `email_send_template_request`. Response: `email_send_template_response`. `id` is the template alias or public id. Do not send `html` or `text` with `template`. Tests must cover this body on `emails.send`. Member template routes accept the public id or the alias. Example get uses `TpLmQr`.

Inbox create sends `host` and `forward_to` from `inbox_create_request`. Show omits `forward_to` when it is null.

The table covers every operation in the PostShiba API catalog. `script/contract-check` compares it with the public OpenAPI document and fails CI when an API operation has no row, a row has no API operation, or a row names a fixture that does not exist. Add the row and fixtures before implementing a new operation in any package.

## Tests

Mock HTTP. No live PostShiba calls.
Load fixtures from `../../fixtures/catalog` relative to the package (repo root `fixtures/catalog`).

Cover:

- Bearer header and `baseUrl` override
- `emails.send` happy path
- `emails.send` with a cluster id sets `X-Capsule-Cluster-Id` and does not change the path
- `emails.send` with `email_send_template_request` posts that body and returns `email_send_template_response`
- cluster send with `Idempotency-Key` and `sandbox`
- every method in the table
- `403` from `error_403.json` and `422` from `error_422.json` raise
- `webhooks.verify` accept and reject
- SMTP password present on create, absent on delete
- webhook `secret` omitted on list and update, present on get/create
- missing `teamId` raises on a team-scoped call
- mail adapter maps from, to, cc, bcc, reply_to, subject, html, text, attachments, headers, and unique_args when this package has one
- from and reply_to keep a display name as `Name <email>`
- Message-ID, In-Reply-To, and References go in `headers`
- unique_args comes from an `X-Capsule-Unique-Args` JSON header when the framework exposes headers

Test command for this package must be what `script/test` runs. See that file.

## Mail adapters

Optional. The HTTP client must import without the framework installed.

- Node: NestJS module that injects the client. Optional peer `@nestjs/common`.
- Python: Django backend `postshiba.django.EmailBackend`.
- PHP: Laravel mailer transport `postshiba` and a Symfony Mailer transport.
- Ruby: ActionMailer delivery method `:postshiba`.
- Elixir: `PostShiba.Swoosh.Adapter`.
- Laravel for Rust: mail driver `postshiba` in its own package, `packages/laravel-rust`. It sends with Laravel's HTTP client, not the blocking `postshiba` crate, and has its own small client instead of a method per operation. With a cluster and a team id it calls `emails.sendOnCluster` with the email's id as the `Idempotency-Key`.

Adapters call `emails.send`.

## README

Ankane style. Short title. One-line purpose. Installation. How It Works. Tiny snippets. No marketing.

Sections, in order:

1. Title and one line
2. Installation
3. How It Works
4. Send an email
5. Mail adapter (only if this package has one)
6. API (one snippet per resource group)
7. Verify webhooks
8. Errors and throttling
9. Contributing with the test command

The Errors and throttling section has a typed error snippet, then a throttling paragraph. A `429` with `error` `throttled` is the hourly send cap. Do not retry that send immediately. Wait until the next hour. Mail adapters do not delay. Catch `throttled` in queued jobs before sending again. Use this package's real exception name. Do not invent `RateLimitExceeded` or a retry-delay env var.

Not published yet, except the npm packages and the `postshiba-laravel` crate. Do not add badges that imply a registry version to any other package.

## Package layout

```
packages/<lang>/
  README.md
  src/ or language-native layout
  tests/
```

Idiomatic names:

- npm `postshiba`
- PyPI `postshiba`
- Composer `postshiba/postshiba`
- gem `postshiba`
- Go module `github.com/postshiba/postshiba-go` (the mirror of `packages/go`)
- Maven `com.postshiba:postshiba`
- crate `postshiba`
- crate `postshiba-laravel` (Laravel for Rust driver, on crates.io)
- NuGet `PostShiba`
- Hex `postshiba`
- pub `postshiba`

Language clients, the CLI, and the skills plugin are at `0.2.0`. The Convex, Inngest, Trigger.dev, WordPress, and Laravel for Rust adapters stay at `0.1.0`. Packages never publish themselves: releases go through `script/split-push`, `script/npm-publish`, and `script/crate-publish` from `main`.
