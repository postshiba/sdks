use crate::Error;
use serde_json::Value;
use std::io::Read;

const DEFAULT_BASE_URL: &str = "https://app.postshiba.com";

#[derive(Clone)]
pub struct Client {
    api_key: String,
    base_url: String,
    team_id: Option<String>,
}

impl Client {
    pub fn new(api_key: impl Into<String>) -> Self {
        Self {
            api_key: api_key.into(),
            base_url: DEFAULT_BASE_URL.to_owned(),
            team_id: None,
        }
    }

    pub fn base_url(mut self, base_url: impl Into<String>) -> Self {
        let url = base_url.into();
        self.base_url = url.trim_end_matches('/').to_owned();
        self
    }

    pub fn team_id(mut self, team_id: impl AsRef<str>) -> Self {
        self.team_id = Some(team_id.as_ref().to_owned());
        self
    }

    pub fn users(&self) -> Users<'_> {
        Users { client: self }
    }

    pub fn emails(&self) -> Emails<'_> {
        Emails { client: self }
    }

    pub fn clusters(&self) -> Clusters<'_> {
        Clusters { client: self }
    }

    pub fn sending_domains(&self) -> SendingDomains<'_> {
        SendingDomains { client: self }
    }

    pub fn network(&self) -> Network<'_> {
        Network { client: self }
    }

    pub fn tenants(&self) -> Tenants<'_> {
        Tenants { client: self }
    }

    pub fn inboxes(&self) -> Inboxes<'_> {
        Inboxes { client: self }
    }

    pub fn messages(&self) -> Messages<'_> {
        Messages { client: self }
    }

    pub fn events(&self) -> Events<'_> {
        Events { client: self }
    }

    pub fn smtp_credentials(&self) -> SmtpCredentials<'_> {
        SmtpCredentials { client: self }
    }

    pub fn webhooks(&self) -> Webhooks<'_> {
        Webhooks { client: self }
    }

    pub fn suppressions(&self) -> Suppressions<'_> {
        Suppressions { client: self }
    }

    pub fn templates(&self) -> Templates<'_> {
        Templates { client: self }
    }

    pub fn firewall(&self) -> Firewall<'_> {
        Firewall { client: self }
    }

    pub fn ip_pools(&self) -> IpPools<'_> {
        IpPools { client: self }
    }

    pub fn outbound_messages(&self) -> OutboundMessages<'_> {
        OutboundMessages { client: self }
    }

    pub fn outbound_retention(&self) -> OutboundRetention<'_> {
        OutboundRetention { client: self }
    }

    pub fn dkim_signing(&self) -> DkimSigning<'_> {
        DkimSigning { client: self }
    }

    pub fn recipients(&self) -> Recipients<'_> {
        Recipients { client: self }
    }

    pub fn analytics(&self) -> Analytics<'_> {
        Analytics { client: self }
    }

    pub fn status(&self) -> Status<'_> {
        Status { client: self }
    }

    pub fn planned_sends(&self) -> PlannedSends<'_> {
        PlannedSends { client: self }
    }

    pub fn support_tickets(&self) -> SupportTickets<'_> {
        SupportTickets { client: self }
    }

    pub fn shield_sites(&self) -> ShieldSites<'_> {
        ShieldSites { client: self }
    }

    fn team(&self) -> Result<&str, Error> {
        self.team_id.as_deref().ok_or_else(Error::missing_team_id)
    }

    fn request(
        &self,
        method: &str,
        path: &str,
        body: Option<&Value>,
        extra: &[(&str, &str)],
    ) -> Result<Value, Error> {
        self.request_query(method, path, &[], body, extra)
    }

    fn request_query(
        &self,
        method: &str,
        path: &str,
        query: &[(&str, String)],
        body: Option<&Value>,
        extra: &[(&str, &str)],
    ) -> Result<Value, Error> {
        let bytes = self.request_bytes_query(method, path, query, body, extra)?;
        if bytes.is_empty() {
            return Ok(Value::Object(Default::default()));
        }
        serde_json::from_slice(&bytes).map_err(|err| Error::message(err.to_string()))
    }

    fn request_bytes(
        &self,
        method: &str,
        path: &str,
        body: Option<&Value>,
        extra: &[(&str, &str)],
    ) -> Result<Vec<u8>, Error> {
        self.request_bytes_query(method, path, &[], body, extra)
    }

    fn request_bytes_query(
        &self,
        method: &str,
        path: &str,
        query: &[(&str, String)],
        body: Option<&Value>,
        extra: &[(&str, &str)],
    ) -> Result<Vec<u8>, Error> {
        let url = format!("{}{}", self.base_url, path);
        let mut req = ureq::request(method, &url)
            .set("Authorization", &format!("Bearer {}", self.api_key))
            .set("Accept", "application/json");
        for (name, value) in query {
            req = req.query(name, value);
        }
        for (name, value) in extra {
            req = req.set(name, value);
        }
        let result = match body {
            Some(payload) => req.send_json(payload),
            None => req.call(),
        };
        match result {
            Ok(response) => read_body(response),
            Err(ureq::Error::Status(_, response)) => {
                let bytes = read_body(response)?;
                let text = String::from_utf8_lossy(&bytes);
                Err(Error::from_body(&text))
            }
            Err(err) => Err(Error::message(err.to_string())),
        }
    }
}

fn read_body(response: ureq::Response) -> Result<Vec<u8>, Error> {
    let mut bytes = Vec::new();
    response
        .into_reader()
        .read_to_end(&mut bytes)
        .map_err(|err| Error::message(err.to_string()))?;
    Ok(bytes)
}

pub struct Users<'a> {
    client: &'a Client,
}

impl Users<'_> {
    pub fn me(&self) -> Result<Value, Error> {
        self.client.request("GET", "/api/v1/users/me", None, &[])
    }
}

pub struct Emails<'a> {
    client: &'a Client,
}

impl Emails<'_> {
    pub fn send(&self, body: &Value) -> Result<Value, Error> {
        self.client
            .request("POST", "/api/v1/emails", Some(body), &[])
    }

    pub fn send_with(&self, body: &Value, cluster_id: impl AsRef<str>) -> Result<Value, Error> {
        let id = cluster_id.as_ref();
        self.client.request(
            "POST",
            "/api/v1/emails",
            Some(body),
            &[("X-Capsule-Cluster-Id", id)],
        )
    }

    pub fn send_on_cluster(
        &self,
        cluster_id: impl AsRef<str>,
        body: &Value,
        idempotency_key: Option<&str>,
        sandbox: bool,
    ) -> Result<Value, Error> {
        let team_id = self.client.team()?;
        let path = format!(
            "/api/v1/teams/{}/clusters/{}/sends",
            team_id,
            cluster_id.as_ref()
        );
        let mut payload = body.clone();
        if sandbox {
            payload
                .as_object_mut()
                .ok_or_else(|| Error::message("send body must be a JSON object"))?
                .insert("sandbox".into(), Value::Bool(true));
        }
        if let Some(key) = idempotency_key {
            self.client
                .request("POST", &path, Some(&payload), &[("Idempotency-Key", key)])
        } else {
            self.client.request("POST", &path, Some(&payload), &[])
        }
    }

    pub fn send_bulk(&self, body: &Value) -> Result<Value, Error> {
        self.client
            .request("POST", "/api/v1/emails/bulk", Some(body), &[])
    }

    pub fn send_bulk_with(
        &self,
        body: &Value,
        cluster_id: impl AsRef<str>,
    ) -> Result<Value, Error> {
        let id = cluster_id.as_ref();
        self.client.request(
            "POST",
            "/api/v1/emails/bulk",
            Some(body),
            &[("X-Capsule-Cluster-Id", id)],
        )
    }

    pub fn list_bulk(&self, reference: Option<&str>) -> Result<Value, Error> {
        let mut query = Vec::new();
        if let Some(reference) = reference {
            query.push(("reference", reference.to_owned()));
        }
        self.client
            .request_query("GET", "/api/v1/emails/bulk", &query, None, &[])
    }

    pub fn get_bulk(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/emails/bulk/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }
}

pub struct Clusters<'a> {
    client: &'a Client,
}

impl Clusters<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/clusters", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/clusters", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn update(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }

    pub fn suspend(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}/suspend", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn resume(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}/resume", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }

    pub fn boost(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}/boost", id.as_ref());
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn extend_boost(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}/extend_boost", id.as_ref());
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn cancel_boost(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}/cancel_boost", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn reactivate(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}/reactivate", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn set_auto_boost(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/clusters/{}/auto_boost", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }
}

pub struct SendingDomains<'a> {
    client: &'a Client,
}

impl SendingDomains<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/sending_domains", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/sending_domains", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn update(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }

    pub fn refresh(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/refresh", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn verify(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/verify", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn suspend(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/suspend", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn resume(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/resume", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn make_primary(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/make_primary", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }

    pub fn flush_queue(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/flush_queue", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn move_to(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/move", id.as_ref());
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn can_i_send_this(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/can_i_send_this", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn can_i_send_this_result(
        &self,
        id: impl AsRef<str>,
        token: impl AsRef<str>,
    ) -> Result<Value, Error> {
        let path = format!("/api/v1/sending_domains/{}/can_i_send_this", id.as_ref());
        let query = [("token", token.as_ref().to_owned())];
        self.client.request_query("GET", &path, &query, None, &[])
    }
}

pub struct Tenants<'a> {
    client: &'a Client,
}

impl Tenants<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/tenants", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/tenants/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/tenants", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/tenants/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }

    pub fn update(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/tenants/{}", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }

    pub fn suspend(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/tenants/{}/suspend", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn resume(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/tenants/{}/resume", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }
}

pub struct Inboxes<'a> {
    client: &'a Client,
}

impl Inboxes<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/inboxes", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/inboxes/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/inboxes", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn verify(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/inboxes/{}/verify", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/inboxes/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }

    pub fn update(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/inboxes/{}", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }
}

pub struct Messages<'a> {
    client: &'a Client,
}

impl Messages<'_> {
    pub fn list(&self, inbox_id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/inboxes/{}/inbound_messages", inbox_id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, inbox_id: impl AsRef<str>, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!(
            "/api/v1/inboxes/{}/inbound_messages/{}",
            inbox_id.as_ref(),
            id.as_ref()
        );
        self.client.request("GET", &path, None, &[])
    }

    pub fn download_attachment(
        &self,
        inbox_id: impl AsRef<str>,
        id: impl AsRef<str>,
        index: u32,
    ) -> Result<Vec<u8>, Error> {
        let path = format!(
            "/api/v1/inboxes/{}/inbound_messages/{}/attachments/{index}",
            inbox_id.as_ref(),
            id.as_ref()
        );
        self.client.request_bytes("GET", &path, None, &[])
    }
}

pub struct Events<'a> {
    client: &'a Client,
}

impl Events<'_> {
    pub fn list_team(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/message_events", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn list(&self, cluster_id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!(
            "/api/v1/teams/{}/clusters/{}/message_events",
            self.client.team()?,
            cluster_id.as_ref()
        );
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/message_events/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }
}

pub struct SmtpCredentials<'a> {
    client: &'a Client,
}

impl SmtpCredentials<'_> {
    pub fn create(&self, cluster_id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!(
            "/api/v1/teams/{}/clusters/{}/smtp_credentials",
            self.client.team()?,
            cluster_id.as_ref()
        );
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn delete(&self, cluster_id: impl AsRef<str>, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!(
            "/api/v1/teams/{}/clusters/{}/smtp_credentials/{}",
            self.client.team()?,
            cluster_id.as_ref(),
            id.as_ref()
        );
        self.client.request("DELETE", &path, None, &[])
    }

    pub fn enable(&self, cluster_id: impl AsRef<str>, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!(
            "/api/v1/teams/{}/clusters/{}/smtp_credentials/{}/enable",
            self.client.team()?,
            cluster_id.as_ref(),
            id.as_ref()
        );
        self.client.request("POST", &path, None, &[])
    }
}

pub struct Webhooks<'a> {
    client: &'a Client,
}

impl Webhooks<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/webhook_endpoints", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/webhook_endpoints/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/webhook_endpoints", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn update(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/webhook_endpoints/{}", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/webhook_endpoints/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }

    pub fn send_test(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/webhook_endpoints/{}/send_test", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }
}

pub struct Suppressions<'a> {
    client: &'a Client,
}

impl Suppressions<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/suppressions", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/suppressions", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn import(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/suppressions/import", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/suppressions/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }

    pub fn bulk_delete(&self, body: &Value) -> Result<Value, Error> {
        let path = format!(
            "/api/v1/teams/{}/suppressions/bulk_delete",
            self.client.team()?
        );
        self.client.request("POST", &path, Some(body), &[])
    }
}

pub struct Firewall<'a> {
    client: &'a Client,
}

impl Firewall<'_> {
    pub fn get(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/firewall", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn update(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/firewall", self.client.team()?);
        self.client.request("PATCH", &path, Some(body), &[])
    }

    pub fn add_entry(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/firewall_entries", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn delete_entry(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/firewall_entries/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }
}

pub struct Network<'a> {
    client: &'a Client,
}

impl Network<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/network", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/network", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn assign(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/network/assign", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn unassign(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/network/unassign", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn switch(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/network/switch", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn release(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/network/release", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn warmup(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/network/warmup", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }
}

pub struct Templates<'a> {
    client: &'a Client,
}

impl Templates<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/templates", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/templates/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/templates", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn update(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/templates/{}", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }

    pub fn publish(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/templates/{}/publish", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn duplicate(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/templates/{}/duplicate", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/templates/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }
}

pub struct IpPools<'a> {
    client: &'a Client,
}

impl IpPools<'_> {
    pub fn list(&self, classification: Option<&str>) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/ip_pools", self.client.team()?);
        let mut query = Vec::new();
        if let Some(classification) = classification {
            query.push(("classification", classification.to_owned()));
        }
        self.client.request_query("GET", &path, &query, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/ip_pools/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/ip_pools", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn update(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/ip_pools/{}", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/ip_pools/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }

    pub fn add_ip(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/ip_pools/{}/add_ip", id.as_ref());
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn remove_ip(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/ip_pools/{}/remove_ip", id.as_ref());
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn attach(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/ip_pools/{}/attach", id.as_ref());
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn detach(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/ip_pools/{}/detach", id.as_ref());
        self.client.request("POST", &path, Some(body), &[])
    }
}

/// Optional query parameters for `outbound_messages().list`. Unset fields are not sent.
#[derive(Clone, Debug, Default)]
pub struct OutboundMessageListQuery {
    pub q: Option<String>,
    pub before: Option<String>,
    pub limit: Option<u32>,
}

pub struct OutboundMessages<'a> {
    client: &'a Client,
}

impl OutboundMessages<'_> {
    pub fn list(&self, params: &OutboundMessageListQuery) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/outbound_messages", self.client.team()?);
        let mut query = Vec::new();
        if let Some(q) = &params.q {
            query.push(("q", q.clone()));
        }
        if let Some(before) = &params.before {
            query.push(("before", before.clone()));
        }
        if let Some(limit) = params.limit {
            query.push(("limit", limit.to_string()));
        }
        self.client.request_query("GET", &path, &query, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/outbound_messages/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    /// Returns the stored message as `message/rfc822` text.
    pub fn raw(&self, id: impl AsRef<str>) -> Result<String, Error> {
        let path = format!("/api/v1/outbound_messages/{}/raw", id.as_ref());
        let bytes = self.client.request_bytes("GET", &path, None, &[])?;
        Ok(String::from_utf8_lossy(&bytes).into_owned())
    }

    pub fn download_attachment(&self, id: impl AsRef<str>, index: u32) -> Result<Vec<u8>, Error> {
        let path = format!(
            "/api/v1/outbound_messages/{}/attachments/{index}",
            id.as_ref()
        );
        self.client.request_bytes("GET", &path, None, &[])
    }
}

pub struct OutboundRetention<'a> {
    client: &'a Client,
}

impl OutboundRetention<'_> {
    pub fn get(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/outbound_retention", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn update(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/outbound_retention", self.client.team()?);
        self.client.request("PATCH", &path, Some(body), &[])
    }
}

pub struct DkimSigning<'a> {
    client: &'a Client,
}

impl DkimSigning<'_> {
    pub fn get(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/dkim_signing", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn update(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/dkim_signing", self.client.team()?);
        self.client.request("PATCH", &path, Some(body), &[])
    }
}

pub struct Recipients<'a> {
    client: &'a Client,
}

impl Recipients<'_> {
    pub fn get(&self, email: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/recipients", self.client.team()?);
        let query = [("email", email.as_ref().to_owned())];
        self.client.request_query("GET", &path, &query, None, &[])
    }
}

/// Optional query parameters for `analytics().get`. Unset fields are not sent.
#[derive(Clone, Debug, Default)]
pub struct AnalyticsQuery {
    pub since: Option<String>,
    pub until: Option<String>,
    pub dimension: Option<String>,
    pub min_processed: Option<u64>,
    pub compare: Option<bool>,
    pub compare_since: Option<String>,
    pub compare_until: Option<String>,
}

pub struct Analytics<'a> {
    client: &'a Client,
}

impl Analytics<'_> {
    pub fn get(&self, params: &AnalyticsQuery) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/analytics", self.client.team()?);
        let mut query = Vec::new();
        if let Some(since) = &params.since {
            query.push(("since", since.clone()));
        }
        if let Some(until) = &params.until {
            query.push(("until", until.clone()));
        }
        if let Some(dimension) = &params.dimension {
            query.push(("dimension", dimension.clone()));
        }
        if let Some(min_processed) = params.min_processed {
            query.push(("min_processed", min_processed.to_string()));
        }
        if let Some(compare) = params.compare {
            query.push(("compare", compare.to_string()));
        }
        if let Some(compare_since) = &params.compare_since {
            query.push(("compare_since", compare_since.clone()));
        }
        if let Some(compare_until) = &params.compare_until {
            query.push(("compare_until", compare_until.clone()));
        }
        self.client.request_query("GET", &path, &query, None, &[])
    }
}

pub struct Status<'a> {
    client: &'a Client,
}

impl Status<'_> {
    pub fn get(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/status", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }
}

pub struct PlannedSends<'a> {
    client: &'a Client,
}

impl PlannedSends<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/planned_sends", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/planned_sends/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/planned_sends", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn cancel(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/planned_sends/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }
}

pub struct SupportTickets<'a> {
    client: &'a Client,
}

impl SupportTickets<'_> {
    pub fn list(&self, all: Option<bool>) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/support_tickets", self.client.team()?);
        let mut query = Vec::new();
        if let Some(all) = all {
            query.push(("all", all.to_string()));
        }
        self.client.request_query("GET", &path, &query, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/support_tickets/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/support_tickets", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn reply(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/support_tickets/{}/reply", id.as_ref());
        self.client.request("POST", &path, Some(body), &[])
    }
}

pub struct ShieldSites<'a> {
    client: &'a Client,
}

impl ShieldSites<'_> {
    pub fn list(&self) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/shield_sites", self.client.team()?);
        self.client.request("GET", &path, None, &[])
    }

    pub fn get(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/shield_sites/{}", id.as_ref());
        self.client.request("GET", &path, None, &[])
    }

    pub fn create(&self, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/teams/{}/shield_sites", self.client.team()?);
        self.client.request("POST", &path, Some(body), &[])
    }

    pub fn update(&self, id: impl AsRef<str>, body: &Value) -> Result<Value, Error> {
        let path = format!("/api/v1/shield_sites/{}", id.as_ref());
        self.client.request("PATCH", &path, Some(body), &[])
    }

    pub fn rotate_secret(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/shield_sites/{}/rotate_secret", id.as_ref());
        self.client.request("POST", &path, None, &[])
    }

    pub fn delete(&self, id: impl AsRef<str>) -> Result<Value, Error> {
        let path = format!("/api/v1/shield_sites/{}", id.as_ref());
        self.client.request("DELETE", &path, None, &[])
    }
}
