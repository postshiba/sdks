# Changelog

## 0.1.0

Initial release for Laravel for Rust 0.1.4. Adds the `postshiba` mail driver, with unique args, templates, per-mailer clusters and tenants, and idempotent sends on a cluster. Adds a PostShiba API client that uses Laravel's HTTP client. Adds a webhook endpoint that verifies each delivery and dispatches it as a Laravel event.
