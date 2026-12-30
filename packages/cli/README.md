# PostShiba CLI

Terminal app for the PostShiba API. Interactive prompts for humans. JSON for scripts.

## Installation

```sh
npm install -g @postshiba/cli
```

Node 20 or later. One-off: `npx @postshiba/cli`. Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

## Sign in

```sh
postshiba login
```

The key can also come from `--api-key` or `POSTSHIBA_API_KEY`. Team id comes from `--team`, `POSTSHIBA_TEAM_ID`, or a prompt. Config is `$XDG_CONFIG_HOME/postshiba/config.json`, else `~/.config/postshiba/config.json`, mode `0600`.

```sh
postshiba whoami
postshiba logout
```

## Send

```sh
postshiba send --from hello@mail.example.com --to you@example.com --subject "Hi" --text "hello"
```

`--cluster` sets `X-Capsule-Cluster-Id` on `POST /api/v1/emails`. `--sandbox` and `--idempotency-key` post to the cluster send path and need `--cluster`.

```sh
postshiba send --cluster NmQpXr --sandbox --from hello@mail.example.com --to you@example.com --subject "Test" --text "sandbox"
```

Template send. Pass `--template` and `--var`. Skip `--html` and `--text`.

```sh
postshiba send --from hello@mail.example.com --to you@example.com --template welcome --var name=Ada
```

## Send a calendar invitation

Use `jq` to read UTF-8 iCalendar text into the JSON body. Match the file's `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). `--attach` sends a downloadable file.

```sh
jq -n --rawfile ics invite.ics '{calendar: {method: "REQUEST", content: $ics}}' |
  postshiba send --data - --from hello@mail.example.com --to you@example.com \
    --subject "Team meeting" --text "Join us for the team meeting."
```

## Send in bulk

`emails send-bulk` posts up to 1,000 `messages` in one request. Each message has `to`, optional `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values.

```sh
postshiba emails send-bulk --data @invites.json
postshiba emails list-bulk --reference invites-2026-11-28
```

`invites.json`:

```json
{
  "from": "Party <hello@mail.example.com>",
  "subject": "{{ name }}, you're invited",
  "html": "<p>RSVP at {{ rsvp_url }}</p>",
  "text": "RSVP at {{ rsvp_url }}",
  "reply_to": "rsvp+{{ guest_id }}@inbox.example.com",
  "headers": {
    "List-Unsubscribe": "<{{ unsubscribe_url }}>",
    "List-Unsubscribe-Post": "List-Unsubscribe=One-Click"
  },
  "unique_args": {
    "event_id": "evt_1"
  },
  "reference": "invites-2026-11-28",
  "messages": [
    {
      "to": "ada@example.com",
      "name": "Ada",
      "variables": {
        "guest_id": "g1",
        "rsvp_url": "https://example.com/r/g1",
        "unsubscribe_url": "https://example.com/u/g1"
      },
      "unique_args": {
        "invite_id": "inv_1"
      }
    }
  ]
}
```

`--cluster` sets `X-Capsule-Cluster-Id`. Bulk sends take no idempotency key. Set `reference`, and check `emails list-bulk --reference` before you retry a request that timed out.

## Resources

```
postshiba <resource> <action> [ids...] [--data JSON | --data @file.json | --data -]
```

```sh
postshiba clusters list
postshiba clusters get NmQpXr
postshiba sending-domains create --data '{"name":"mail.example.com"}'
postshiba messages download-attachment PqRzMn GxTyVu 1 --output photo.png
postshiba outbound-messages raw OuTbMs --output receipt.eml
```

`postshiba help` lists every resource and action. `postshiba help <resource>` shows ids and flags for each action.

Some actions take query flags. Optional ones are in brackets in help. Booleans such as `--compare` and `--all` send `true`.

```sh
postshiba recipients get --email ada@example.com
postshiba sending-domains can-i-send-this-result HsVtYk --token tok_cist
postshiba outbound-messages list --q receipt --limit 25
postshiba analytics get --since 2026-11-01 --until 2026-11-28 --compare
postshiba support-tickets list --all
```

`recipients get` needs `--email` and `sending-domains can-i-send-this-result` needs `--token`. A flag the action does not take exits 2.

`delete`, `suspend`, `release`, `unassign`, `cancel`, `rotate-secret`, `flush-queue`, `remove-ip`, `detach`, and `bulk-delete` ask before they run. `--yes` skips the confirm. Plain mode needs `--yes`.

## Plain mode

Scripts and agents should pass `--json`. `--no-input`, a non-TTY, or `CI` also force plain mode. Plain mode never prompts. Success prints 2-space API JSON. Missing input exits 2.

```sh
postshiba doctor --json
postshiba clusters list --json
```

## Agent skill

```sh
postshiba skills install
npx skills add postshiba/postshiba-cli
```

`--global` writes under the home directory. `--target cursor|claude|agents` picks the skill folder.

## Errors

Non-2xx responses print `Error: <message>` and, when present, `(field: <field>)`. Exit 1.

A `429` with `error` `throttled` is the cluster hourly send limit. The CLI prints that line and exits. Do not retry that send immediately. Wait until the next hour.

## Contributing

```sh
npm install
npm test
```

Tests mock HTTP. They do not call production.
