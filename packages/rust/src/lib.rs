mod client;
mod error;
pub mod webhooks;

pub use client::{
    Analytics, AnalyticsQuery, Client, Clusters, DkimSigning, Emails, Events, Firewall, Inboxes,
    IpPools, Messages, Network, OutboundMessageListQuery, OutboundMessages, OutboundRetention,
    PlannedSends, Recipients, SendingDomains, ShieldSites, SmtpCredentials, Status, SupportTickets,
    Suppressions, Templates, Tenants, Users, Webhooks,
};
pub use error::Error;
