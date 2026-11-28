---
name: postshiba-cli
description: Uses the PostShiba CLI to manage infrastructure and send mail from a terminal, script, or CI. Use when the user wants to manage PostShiba or send mail from a terminal, script, or CI, or when the `postshiba` command is installed or should be.
---

# PostShiba CLI

Drive PostShiba from a terminal, script, or CI with the `postshiba` command. Always pass `--json` so the CLI never prompts. A non-TTY or set `CI` also forces plain mode.

For Cursor MCP workflows (first send, DNS walkthroughs, hosted inboxes), use the sibling skills in this plugin: `postshiba`, `postshiba-first-send`, `postshiba-create-cluster`, `postshiba-create-credentials`, `postshiba-send-test-email`, `postshiba-create-mailbox`, `postshiba-send-from-domain`, `postshiba-import-dkim`.

## Install

```bash
npm install -g @postshiba/cli
postshiba --version
```

One-off: `npx @postshiba/cli`. If `--version` fails, install, then check again.

## Credentials

Read credentials from the environment. Never echo the API key.

| Setting | Env |
| --- | --- |
| API key | `POSTSHIBA_API_KEY` |
| Team id | `POSTSHIBA_TEAM_ID` |
| Default cluster | `POSTSHIBA_CLUSTER_ID` |

Team-scoped commands need a team id. Never guess it. Prefer env over `postshiba login`. Login prompts.

## Start

1. Confirm the binary with `postshiba --version`.
2. Run `postshiba doctor --json`.
3. Fix what `doctor` reports before sending.

`doctor` checks the key, team id, a cluster with `sending_ready`, and a verified sending domain.

## Resource commands

```
postshiba <resource> <action> [ids...] --json [--data JSON | --data @file.json | --data -]
```

Ids are public letter-only Hashids. Pass them in path order. Pass `--data` when the action has a request body (`create`, `update`, `boost`, `extend-boost`, `set-auto-boost`, `assign`, `unassign`, `switch`, `release`, `warmup`, `add-ip`, `remove-ip`, `attach`, `detach`, `move`, `import`, `bulk-delete`, `add-entry`, `reply`, `send-bulk`). `postshiba help <resource>` lists ids and flags for each action.

| Resource | Actions |
| --- | --- |
| `clusters` | `list` `get` `create` `update` `suspend` `resume` `delete` `boost` `extend-boost` `cancel-boost` `reactivate` `set-auto-boost` |
| `emails` | `send-bulk` `list-bulk` `get-bulk` |
| `network` | `list` `create` `assign` `unassign` `switch` `release` `warmup` |
| `ip-pools` | `list` `get` `create` `update` `delete` `add-ip` `remove-ip` `attach` `detach` |
| `sending-domains` | `list` `get` `create` `update` `refresh` `verify` `suspend` `resume` `make-primary` `delete` `flush-queue` `move` `can-i-send-this` `can-i-send-this-result` |
| `tenants` | `list` `get` `create` `update` `suspend` `resume` `delete` |
| `inboxes` | `list` `get` `create` `update` `verify` `delete` |
| `messages` | `list` `get` `download-attachment` |
| `events` | `list-team` `list` `get` |
| `outbound-messages` | `list` `get` `raw` `download-attachment` |
| `outbound-retention` | `get` `update` |
| `dkim-signing` | `get` `update` |
| `recipients` | `get` |
| `analytics` | `get` |
| `status` | `get` |
| `planned-sends` | `list` `get` `create` `cancel` |
| `support-tickets` | `list` `get` `create` `reply` |
| `smtp-credentials` | `create` `delete` `enable` |
| `webhooks` | `list` `get` `create` `update` `delete` `send-test` |
| `templates` | `list` `get` `create` `update` `publish` `duplicate` `delete` |
| `suppressions` | `list` `create` `import` `delete` `bulk-delete` |
| `firewall` | `get` `update` `add-entry` `delete-entry` |
| `shield-sites` | `list` `get` `create` `update` `rotate-secret` `delete` |

Also: `whoami`, `send`, `doctor`, `help`, `skills install`. `messages download-attachment`, `outbound-messages download-attachment`, and `outbound-messages raw` write bytes to `--output PATH`, else stdout.

Query flags. Send only what the user asked for. Booleans (`--compare`, `--all`) send `true`.

| Command | Flags |
| --- | --- |
| `recipients get` | `--email` (required) |
| `sending-domains can-i-send-this-result <id>` | `--token` (required, from `can-i-send-this`) |
| `outbound-messages list` | `--q` `--before` `--limit` |
| `analytics get` | `--since` `--until` `--dimension` `--min-processed` `--compare` `--compare-since` `--compare-until` |
| `ip-pools list` | `--classification` |
| `support-tickets list` | `--all` |
| `emails list-bulk` | `--reference` |

```bash
postshiba clusters list --json
postshiba clusters get NmQpXr --json
postshiba sending-domains create --json --data '{"name":"mail.example.com"}'
postshiba messages get PqRzMn GxTyVu --json
postshiba recipients get --json --email ada@example.com
```

## Send

Required: `--from` and at least one `--to`.

Plain:

```bash
postshiba send --json --from hello@mail.example.com --to you@example.com --subject "Hi" --text "Hello"
```

Template. Pass `--var KEY=VALUE` for each Liquid variable. Do not also pass `--html` or `--text`.

```bash
postshiba send --json --from hello@mail.example.com --to you@example.com --template welcome --var name=Ada
```

Sandbox test. Requires `--cluster`. Success returns `queued: false`. The message is not delivered.

```bash
postshiba send --json --cluster NmQpXr --sandbox --from hello@mail.example.com --to you@example.com --subject "Test" --text "Sandbox"
```

Idempotent cluster send. Requires `--cluster`.

```bash
postshiba send --json --cluster NmQpXr --idempotency-key run-1 --from hello@mail.example.com --to you@example.com --subject "Hi" --text "Hello"
```

`--sandbox` and `--idempotency-key` post to the cluster send path. `--cluster` alone on a plain send sets the cluster header and keeps `POST /api/v1/emails`.

Bulk send. Up to 1,000 `messages`, each with `to`, optional `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values. `--cluster` sets the cluster header. There is no idempotency key: set `reference`, and before retrying a request that timed out, run `emails list-bulk --reference` to check whether it landed.

```bash
postshiba emails send-bulk --json --data @invites.json
postshiba emails list-bulk --json --reference invites-2026-11-28
```

## Exit codes

- `0` success. stdout is 2-space API JSON.
- `1` API error. stderr is `Error: <message>` and, when present, `(field: <field>)`. A `429` with `error` `throttled` is the hourly send cap. Wait until the next hour. Do not retry immediately.
- `2` usage error. Missing input, bad JSON, or a destructive action without `--yes`.

## Destructive actions

`delete`, `suspend`, `release`, `unassign`, `cancel`, `rotate-secret`, `flush-queue`, `remove-ip`, `detach`, and `bulk-delete` need `--yes` in plain mode. `flush-queue` bounces the domain's queued mail. Pass `--yes` only when the user explicitly asked for that destructive action.

## Secrets

Never echo the API key. Keep SMTP passwords and webhook secrets out of logs. An SMTP password appears once on create.
