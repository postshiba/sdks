# PostShiba PHP

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

PHP client for the PostShiba API.

Install from GitHub. Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

## Installation

```json
{
  "repositories": [
    {
      "type": "vcs",
      "url": "https://github.com/postshiba/postshiba-php"
    }
  ],
  "require": {
    "postshiba/postshiba": "dev-main"
  }
}
```

## How It Works

A thin HTTPS client. You pass a platform application token. Calls go to `/api/v1` as JSON. Team-scoped paths need `teamId` on the constructor. `GET /users/me` does not return one, so the client will not guess.

## Send an email

```php
use PostShiba\PostShiba;

$client = new PostShiba(getenv('POSTSHIBA_API_KEY'), null, 'KjkAJW');

$client->emails->send([
    'from' => 'hello@mail.example.com',
    'to' => ['you@example.com'],
    'subject' => 'PostShiba test',
    'text' => 'hello from PostShiba',
    'html' => '<p>hello from PostShiba</p>',
]);
```

Pass a cluster id to send `X-Capsule-Cluster-Id`. The path stays `POST /api/v1/emails`.

```php
$client->emails->send($params, 'NmQpXr');
```

Cluster send with an idempotency key and sandbox:

```php
$client->emails->sendOnCluster("NmQpXr", $params, 'idem-1', true);
```

Send a published template instead of html and text.

```php
$client->emails->send([
    'to' => ['you@example.com'],
    'template' => ['id' => 'welcome', 'variables' => ['name' => 'Ada']],
]);
```

### Send a calendar invitation

Match `method` to the iCalendar `METHOD`: `REQUEST` for invitations and updates, `CANCEL` for cancellations, or `REPLY` for RSVPs. Use UTF-8 text.

```php
$ics = file_get_contents('invite.ics');
$client->emails->send([
    'from' => 'hello@mail.example.com', 'to' => ['you@example.com'],
    'subject' => 'Team meeting', 'text' => 'Join us for the team meeting.',
    'calendar' => ['method' => 'REQUEST', 'content' => $ics],
]);
```

The Symfony and Laravel transports recognize a `text/calendar` body. On a Symfony `Email` (or inside Laravel's `withSymfonyMessage` callback), set the alternatives together. Calling `attach()` creates a downloadable file.

```php
use Symfony\Component\Mime\Part\Multipart\AlternativePart;
use Symfony\Component\Mime\Part\TextPart;

$email->setBody(new AlternativePart(
    new TextPart('Join us for the team meeting.'),
    new TextPart($ics, 'utf-8', 'calendar'),
));
```

### Send in bulk

Send up to 1,000 `messages` in one request. Each has `to`, an optional `name`, `variables`, and `unique_args`. Liquid such as `{{ name }}` works in `subject`, `html`, `text`, `reply_to`, and header values.

```php
$client->emails->sendBulk([
    'from' => 'Party <hello@mail.example.com>',
    'subject' => "{{ name }}, you're invited",
    'html' => '<p>RSVP at {{ rsvp_url }}</p>',
    'text' => 'RSVP at {{ rsvp_url }}',
    'reply_to' => 'rsvp+{{ guest_id }}@inbox.example.com',
    'headers' => [
        'List-Unsubscribe' => '<{{ unsubscribe_url }}>',
        'List-Unsubscribe-Post' => 'List-Unsubscribe=One-Click',
    ],
    'unique_args' => ['event_id' => 'evt_1'],
    'reference' => 'invites-2026-11-28',
    'messages' => [
        [
            'to' => 'ada@example.com',
            'name' => 'Ada',
            'variables' => [
                'guest_id' => 'g1',
                'rsvp_url' => 'https://example.com/r/g1',
                'unsubscribe_url' => 'https://example.com/u/g1',
            ],
            'unique_args' => ['invite_id' => 'inv_1'],
        ],
    ],
]);
```

Pass a cluster id as the second argument to send `X-Capsule-Cluster-Id`. Bulk sends take no idempotency key. Set `reference`, and check `listBulk` before retrying a request that timed out.

```php
$client->emails->listBulk('invites-2026-11-28');
$client->emails->getBulk("bLkSnD");
```

## Mail adapter

The HTTP client loads without Laravel or Symfony. Adapters live in optional files and call `emails.send` unless you give them a cluster id.

### Laravel

Set the mailer to `postshiba`.

```php
// config/services.php
'postshiba' => [
    'key' => env('POSTSHIBA_API_KEY'),
    'team_id' => env('POSTSHIBA_TEAM_ID'),
],
```

```php
// config/mail.php
'postshiba' => [
    'transport' => 'postshiba',
],
```

```env
MAIL_MAILER=postshiba
POSTSHIBA_API_KEY=...
POSTSHIBA_TEAM_ID=1
```

```php
use Illuminate\Support\Facades\Mail;

Mail::raw('hello from PostShiba', function ($message) {
    $message->from('hello@mail.example.com')
        ->to('you@example.com')
        ->subject('PostShiba test');
});
```

The package registers `PostShiba\Laravel\PostShibaServiceProvider` through Composer.

Set `cluster` on the mailer to send on that cluster with `sendOnCluster`. An `Idempotency-Key` header on the message then becomes the request's idempotency key. It is never sent to the recipient. After a send, the message id is PostShiba's, and skipped addresses are in the message's `X-PostShiba-Suppressed` header.

```php
// config/mail.php
'postshiba' => [
    'transport' => 'postshiba',
    'cluster' => env('POSTSHIBA_CLUSTER_ID'),
],
```

### Symfony Mailer

```yaml
# config/services.yaml
services:
    PostShiba\Symfony\TransportFactory:
        tags: ['mailer.transport_factory']
```

```env
MAILER_DSN=postshiba://API_KEY@default?team_id=KjkAJW
```

```php
use Symfony\Component\Mailer\Mailer;
use Symfony\Component\Mime\Email;
use PostShiba\PostShiba;
use PostShiba\Symfony\Transport;

$mailer = new Mailer(new Transport(new PostShiba(getenv('POSTSHIBA_API_KEY'), null, 'KjkAJW')));
$mailer->send(
    (new Email())
        ->from('hello@mail.example.com')
        ->to('you@example.com')
        ->subject('PostShiba test')
        ->text('hello from PostShiba')
        ->html('<p>hello from PostShiba</p>')
);
```

## API

Optional query parameters are sent only when you set them.

```php
$client->users->me();
```

```php
$client->clusters->list();
$client->clusters->get("NmQpXr");
$client->clusters->create(['cluster' => ['name' => 'edge', 'size' => 'small', 'region' => 'manual', 'plan' => 'nano']]);
$client->clusters->update("NmQpXr", ['cluster' => ['plan' => 'small']]);
$client->clusters->suspend("NmQpXr");
$client->clusters->resume("NmQpXr");
$client->clusters->delete("NmQpXr");
$client->clusters->boost("NmQpXr", ['sku' => 'small_to_large']);
$client->clusters->extendBoost("NmQpXr", ['idempotency_key' => 'extend-1']);
$client->clusters->cancelBoost("NmQpXr");
$client->clusters->reactivate("NmQpXr");
$client->clusters->setAutoBoost("NmQpXr", ['sku' => 'small_to_medium', 'monthly_limit' => 3]);
```

```php
$client->network->list();
$client->network->create(['ip_address_id' => 'IpQwEr', 'cluster_id' => 'NmQpXr']);
$client->network->assign(['ip_address_id' => 'IpQwEr', 'cluster_id' => 'NmQpXr']);
$client->network->unassign(['ip_address_id' => 'IpQwEr', 'cluster_id' => 'NmQpXr']);
$client->network->switch(['ip_address_id' => 'IpQwEr', 'cluster_id' => 'NmQpXr']);
$client->network->release(['ip_address_id' => 'IpQwEr']);
$client->network->warmup(['ip_address_id' => 'IpQwEr', 'warmup_mode' => 'slow']);
```

```php
$client->ipPools->list();
$client->ipPools->list('bulk');
$client->ipPools->get("PoOlIp");
$client->ipPools->create(['name' => 'site_123', 'classification' => 'bulk', 'warmup_overflow' => true]);
$client->ipPools->update("PoOlIp", ['name' => 'site_123_bulk', 'warmup_overflow' => false]);
$client->ipPools->delete("PoOlIp");
$client->ipPools->addIp("PoOlIp", ['ip_address_id' => 'IpQwEr', 'weight' => 100]);
$client->ipPools->removeIp("PoOlIp", ['ip_address_id' => 'IpQwEr']);
$client->ipPools->attach("PoOlIp", ['cluster_id' => 'NmQpXr']);
$client->ipPools->detach("PoOlIp", ['cluster_id' => 'NmQpXr']);
```

```php
$client->sendingDomains->list();
$client->sendingDomains->get("HsVtYk");
$client->sendingDomains->create(['sending_domain' => ['name' => 'mail.example.com', 'tenant_id' => 12]]);
$client->sendingDomains->update("HsVtYk", ['sending_domain' => ['dkim_selector' => 's1', 'dkim_manual' => true]]);
$client->sendingDomains->refresh("HsVtYk");
$client->sendingDomains->verify("HsVtYk");
$client->sendingDomains->suspend("HsVtYk");
$client->sendingDomains->resume("HsVtYk");
$client->sendingDomains->makePrimary("HsVtYk");
$client->sendingDomains->delete("HsVtYk");
$client->sendingDomains->flushQueue("HsVtYk");
$client->sendingDomains->move("HsVtYk", ['sending_domain' => ['tenant_id' => 'WbLcFd']]);
$started = $client->sendingDomains->canISendThis("HsVtYk");
$client->sendingDomains->canISendThisResult("HsVtYk", $started['token']);
```

```php
$client->tenants->list();
$client->tenants->get("WbLcFd");
$client->tenants->create(['tenant' => ['name' => 'Acme Florist']]);
$client->tenants->update("WbLcFd", ['tenant' => ['suppress_hard_bounces' => false]]);
$client->tenants->suspend("WbLcFd");
$client->tenants->resume("WbLcFd");
$client->tenants->delete("WbLcFd");
```

```php
$client->inboxes->list();
$client->inboxes->get("PqRzMn");
$client->inboxes->create(['inbox' => [
    'name' => 'agent',
    'webhook_url' => 'https://hooks.example.com/mail',
    'host' => 'inbound.example.com',
    'forward_to' => 'you@example.com',
]]);
$client->inboxes->update("PqRzMn", ['inbox' => ['webhook_url' => 'https://hooks.example.com/mail', 'webhook_format' => 'json']]);
$client->inboxes->verify("PqRzMn");
$client->inboxes->delete("PqRzMn");
```

```php
$client->messages->list("PqRzMn");
$client->messages->get("PqRzMn", "GxTyVu");
$client->messages->downloadAttachment('PqRzMn', 'GxTyVu', 1);
```

```php
$client->outboundMessages->list(['q' => 'receipt', 'before' => 'OuTbMs', 'limit' => 25]);
$client->outboundMessages->get("OuTbMs");
$client->outboundMessages->raw("OuTbMs"); // message/rfc822 string
$client->outboundMessages->downloadAttachment("OuTbMs", 1);
$client->outboundRetention->get();
$client->outboundRetention->update(['team' => ['outbound_retention_days' => 45]]);
```

```php
$client->events->listTeam();
$client->events->list("NmQpXr");
$client->events->get("JkLmNp");
```

```php
$client->smtpCredentials->create("NmQpXr", ['smtp_credential' => ['tenant_id' => 12]]);
$client->smtpCredentials->delete("NmQpXr", "RvWsXq");
$client->smtpCredentials->enable("NmQpXr", "RvWsXq");
```

```php
$client->webhooks->list();
$client->webhooks->get("CdFgHj");
$client->webhooks->create(['webhook_endpoint' => [
    'url' => 'https://hooks.example.com/capsule',
    'event_types' => ['delivered', 'bounce'],
    'cluster_id' => 'NmQpXr',
]]);
$client->webhooks->update("CdFgHj", ['webhook_endpoint' => [
    'enabled' => false,
    'event_types' => ['delivered', 'bounce'],
]]);
$client->webhooks->delete("CdFgHj");
$client->webhooks->sendTest("CdFgHj");
```

```php
$client->templates->list();
$client->templates->get("welcome");
$client->templates->create(['email_template' => [
    'name' => 'Welcome',
    'alias' => 'welcome',
    'subject' => 'Hi {{ name }}',
    'html' => '<p>Hi {{ name }}</p>',
]]);
$client->templates->update("TpLmQr", ['email_template' => ['subject' => 'Welcome, {{ name }}']]);
$client->templates->publish("TpLmQr");
$client->templates->duplicate("TpLmQr");
$client->templates->delete("TpLmQr");
```

```php
$client->suppressions->list();
$client->suppressions->create(['suppression' => ['email' => 'blocked@example.com', 'tenant_id' => 12]]);
$client->suppressions->import(['emails' => ['blocked@example.com', 'old@example.com'], 'tenant_id' => 'WbLcFd']);
$client->suppressions->delete("YtReWq");
$client->suppressions->bulkDelete([
    'emails' => ['blocked@example.com', 'old@example.com'],
    'reason' => 'bounce',
    'tenant_id' => 'WbLcFd',
    'before' => '2026-02-01T00:00:00Z',
]);
```

```php
$client->firewall->get();
$client->firewall->update(['firewall' => ['enabled_checks' => ['temp_providers', 'plus_addressing']]]);
$client->firewall->addEntry(['firewall_entry' => ['list' => 'deny', 'value' => 'mailinator.com']]);
$client->firewall->deleteEntry("BnMkLo");
```

```php
$client->shieldSites->list();
$client->shieldSites->get("ShLdSt");
$client->shieldSites->create(['shield_site' => [
    'name' => 'Signup',
    'allowed_hostnames' => 'acme.com, app.acme.com',
    'block_hosting' => true,
    'block_free_email' => false,
]]);
$client->shieldSites->update("ShLdSt", ['shield_site' => ['block_free_email' => true]]);
$client->shieldSites->rotateSecret("ShLdSt");
$client->shieldSites->delete("ShLdSt");
```

```php
$client->dkimSigning->get();
$client->dkimSigning->update(['team' => ['sign_with_primary_domain' => false]]);
```

```php
$client->recipients->get('dest@example.com');
$client->analytics->get(['since' => '2026-09-15', 'until' => '2026-09-16', 'dimension' => 'mx_provider', 'compare' => true]);
$client->status->get();
```

```php
$client->plannedSends->list();
$client->plannedSends->get("PlAnSd");
$client->plannedSends->create(['planned_send' => [
    'cluster_id' => 'NmQpXr',
    'volume_per_hour' => 500,
    'scheduled_for' => '2026-09-21T09:00:00Z',
    'name' => 'Launch',
]]);
$client->plannedSends->cancel("PlAnSd");
```

```php
$client->supportTickets->list();
$client->supportTickets->list(true); // sends all=true
$client->supportTickets->get("SuPtKt");
$client->supportTickets->create(['support_ticket' => [
    'subject' => 'Forwarded mail bounces with SPF fail',
    'category' => 'receiving',
    'body' => 'Mail forwarded from our Google Workspace support address bounces with 550 5.7.1 SPF fail.',
]]);
$client->supportTickets->reply("SuPtKt", ['support_ticket_message' => ['body' => 'It still bounces for mail from example.com.']]);
```

## Verify webhooks

HMAC-SHA256 of `{timestamp}.{rawBody}` against `X-Capsule-Signature`. A `sha256=` prefix is stripped. Compare is constant-time.

```php
use PostShiba\Webhooks;

$ok = Webhooks::verify($secret, $timestamp, $rawBody, $signature);
```

## Errors and throttling

Non-2xx responses raise `PostShiba\Error` with `error`, `field`, and `message`.

```php
use PostShiba\Error;

try {
    $client->emails->send($params);
} catch (Error $e) {
    $e->error;
    $e->field;
    $e->getMessage();
}
```

A `429` response with `error` `throttled` means the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour. Laravel and Symfony transports do not delay the job. In a queued mailable, catch `Error` and check `$e->error === 'throttled'` before sending again. `$e->status` is the HTTP status.

Missing `teamId` on a team-scoped call raises `InvalidArgumentException`.

## Contributing

```sh
composer test
```

Tests mock HTTP. They do not call production.
