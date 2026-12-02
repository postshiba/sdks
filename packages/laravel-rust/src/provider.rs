use laravel::config::mail::{CustomMailer, MailerConfig};
use laravel::config::{Config, Env};
use laravel::container::Registrar;
use laravel::foundation::ServiceProvider;
use laravel::mail::{Drivers, MailerDefinition};

use crate::{DRIVER, PostShiba, PostShibaConfig, PostShibaMailer, PostShibaTransport};

/// Registers the `postshiba` mail driver and mailer, the PostShiba client, and the webhook
/// endpoint.
///
/// ```no_run
/// use std::process::ExitCode;
///
/// use laravel::Application;
/// use postshiba_laravel::PostShibaServiceProvider;
///
/// fn main() -> ExitCode {
///     Application::configure()
///         .with_providers(|providers| {
///             providers.add(PostShibaServiceProvider);
///         })
///         .run()
/// }
/// ```
///
/// The provider:
///
/// - reads the [`PostShibaConfig`] section from the environment;
/// - adds a mailer named `postshiba`, so `MAIL_MAILER=postshiba` sends all email through
///   PostShiba. It doesn't change the default mailer itself;
/// - registers a [`PostShiba`] client as a singleton;
/// - registers the webhook endpoint when `POSTSHIBA_WEBHOOK_SECRET` is set.
#[derive(Debug, Clone, Copy, Default)]
pub struct PostShibaServiceProvider;

impl ServiceProvider for PostShibaServiceProvider {
    fn config(&self, config: &mut Config, env: &Env) {
        config.set(PostShibaConfig::from_env(env));
        config
            .mail
            .add_mailer(DRIVER, PostShibaMailer::from_env(env));
    }

    fn register(&self, app: &mut Registrar) {
        register(app.mail());

        app.singleton(async |app| Ok(PostShiba::new(app.config().section::<PostShibaConfig>())));

        let webhooks = app.config().section::<PostShibaConfig>().webhooks.clone();
        if webhooks.secret.is_some() {
            app.routing().routes(move |route| {
                route.post(&webhooks.path, crate::webhooks::handle);
            });
        }
    }
}

/// Registers only the `postshiba` mail driver, for an application that sets the config section
/// and mailers itself.
pub fn register(drivers: &mut Drivers) {
    drivers.extend(DRIVER, async |app, definition| {
        PostShibaTransport::new(
            app.config().section::<PostShibaConfig>(),
            settings(&definition)?,
        )
        .map_err(|error| laravel::Error::new(500, error))
    });
}

/// The mailer's settings, or the defaults for a mailer added as `MailerConfig::custom("postshiba")`.
fn settings(definition: &MailerDefinition) -> laravel::Result<PostShibaMailer> {
    if let MailerConfig::Custom(CustomMailer { settings: None, .. }) = definition.config() {
        return Ok(PostShibaMailer::default());
    }

    definition.settings::<PostShibaMailer>().cloned()
}
