# PostShiba

> [!NOTE]
> [PostShiba skills](https://github.com/postshiba/postshiba-skills) connect agents to MCP for first send, domains, inboxes, and sandbox mail.

WordPress plugin that sends `wp_mail` through PostShiba.

Not on WordPress.org yet.

## Installation

Clone [postshiba/postshiba-wordpress](https://github.com/postshiba/postshiba-wordpress) into `wp-content/plugins/postshiba` and activate the plugin.

```sh
git clone https://github.com/postshiba/postshiba-wordpress wp-content/plugins/postshiba
```

Open pull requests on [postshiba/sdks](https://github.com/postshiba/sdks).

## How It Works

The plugin hooks `pre_wp_mail`. After you set an API key and from address under **Settings → PostShiba**, WordPress mail posts to `/api/v1/emails`. WooCommerce and other plugins that call `wp_mail` go through the same hook. There is no WooCommerce module.

These constants override the saved options when they are defined: `POSTSHIBA_API_KEY`, `POSTSHIBA_FROM_EMAIL`, `POSTSHIBA_FROM_NAME`, `POSTSHIBA_BASE_URL`, `POSTSHIBA_CLUSTER_ID`, `POSTSHIBA_ENABLED`.

## Send an email

```php
wp_mail(
  "you@example.com",
  "PostShiba test",
  "hello from PostShiba"
);
```

Set a cluster id under **Settings → PostShiba**, or define `POSTSHIBA_CLUSTER_ID`. The plugin then sends `X-Capsule-Cluster-Id` on `POST /api/v1/emails`. Omit it and the header is not sent.

```php
define('POSTSHIBA_CLUSTER_ID', 'NmQpXr');
```

## Send a calendar invitation

Use UTF-8 calendar text as the message. Match `method` to the file's `METHOD` (`REQUEST`, `CANCEL` or `REPLY`). Passing the file as an attachment keeps it downloadable.

```php
wp_mail('you@example.com', 'Team meeting', file_get_contents(__DIR__.'/invite.ics'),
    ['Content-Type: text/calendar; charset=UTF-8; method=REQUEST']);
```

## Settings

Open **Settings → PostShiba**. Set the API key, from email, optional from name, optional base URL, and optional cluster id. The default base URL is `https://app.postshiba.com`. Use **Send test email** to mail the current user.

## Errors and throttling

A failed send returns `false` from `wp_mail`. The API body fields are `error`, `field`, and `message`.

If `error` is `throttled`, the cluster hit its hourly send limit. Do not retry that send immediately. Immediate retries hit the same cap. Wait until the next hour.

## Contributing

```sh
composer test
```

Tests mock HTTP. They do not call production.
