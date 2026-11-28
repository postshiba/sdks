use postshiba::{webhooks, AnalyticsQuery, Client, Error, OutboundMessageListQuery};
use serde_json::{json, Value};
use std::collections::HashMap;
use std::io::{Read, Write};
use std::net::TcpListener;
use std::path::PathBuf;
use std::sync::mpsc;
use std::thread;

const TEAM: &str = "KjkAJW";
const CLUSTER: &str = "NmQpXr";
const SENDING_DOMAIN: &str = "HsVtYk";
const TENANT: &str = "WbLcFd";
const INBOX: &str = "PqRzMn";
const MESSAGE: &str = "GxTyVu";
const EVENT: &str = "JkLmNp";
const SMTP_CREDENTIAL: &str = "RvWsXq";
const SUPPRESSION: &str = "YtReWq";
const FIREWALL_ENTRY: &str = "BnMkLo";
const WEBHOOK: &str = "CdFgHj";
const TEMPLATE: &str = "TpLmQr";
const IP_POOL: &str = "PoOlIp";
const OUTBOUND_MESSAGE: &str = "OuTbMs";
const PLANNED_SEND: &str = "PlAnSd";
const SUPPORT_TICKET: &str = "SuPtKt";
const SHIELD_SITE: &str = "ShLdSt";
const BULK_SEND: &str = "bLkSnD";

struct Recorded {
    method: String,
    path: String,
    headers: HashMap<String, String>,
    body: Vec<u8>,
}

impl Recorded {
    fn header(&self, name: &str) -> Option<&str> {
        let needle = name.to_ascii_lowercase();
        self.headers
            .iter()
            .find(|(key, _)| key.to_ascii_lowercase() == needle)
            .map(|(_, value)| value.as_str())
    }

    fn json(&self) -> Value {
        if self.body.is_empty() {
            return Value::Null;
        }
        serde_json::from_slice(&self.body).unwrap()
    }
}

fn catalog_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../fixtures/catalog")
}

fn fixture(name: &str) -> Value {
    let path = catalog_dir().join(format!("{name}.json"));
    let text = std::fs::read_to_string(&path).unwrap_or_else(|err| {
        panic!("read {}: {err}", path.display());
    });
    serde_json::from_str(&text).unwrap()
}

fn array(name: &str) -> Value {
    json!([fixture(name)])
}

fn serve(status: u16, body: &[u8]) -> (String, mpsc::Receiver<Recorded>) {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let addr = listener.local_addr().unwrap();
    let (tx, rx) = mpsc::channel();
    let body = body.to_vec();
    thread::spawn(move || {
        let (mut stream, _) = listener.accept().unwrap();
        let recorded = read_request(&mut stream);
        let reason = if status == 200 { "OK" } else { "Error" };
        let header = format!(
            "HTTP/1.1 {status} {reason}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
            body.len()
        );
        stream.write_all(header.as_bytes()).unwrap();
        stream.write_all(&body).unwrap();
        let _ = tx.send(recorded);
    });
    (format!("http://{addr}"), rx)
}

fn read_request(stream: &mut std::net::TcpStream) -> Recorded {
    let mut buf = Vec::new();
    let mut tmp = [0u8; 1024];
    loop {
        let n = stream.read(&mut tmp).unwrap();
        if n == 0 {
            break;
        }
        buf.extend_from_slice(&tmp[..n]);
        if let Some(pos) = find_headers_end(&buf) {
            let header_text = String::from_utf8_lossy(&buf[..pos]);
            let mut lines = header_text.split("\r\n");
            let request_line = lines.next().unwrap();
            let mut parts = request_line.split_whitespace();
            let method = parts.next().unwrap().to_owned();
            let path = parts.next().unwrap().to_owned();
            let mut headers = HashMap::new();
            let mut content_length = 0usize;
            for line in lines {
                if line.is_empty() {
                    continue;
                }
                if let Some((name, value)) = line.split_once(':') {
                    let value = value.trim().to_owned();
                    if name.eq_ignore_ascii_case("content-length") {
                        content_length = value.parse().unwrap_or(0);
                    }
                    headers.insert(name.trim().to_owned(), value);
                }
            }
            let mut body = buf[pos..].to_vec();
            while body.len() < content_length {
                let n = stream.read(&mut tmp).unwrap();
                if n == 0 {
                    break;
                }
                body.extend_from_slice(&tmp[..n]);
            }
            body.truncate(content_length);
            return Recorded {
                method,
                path,
                headers,
                body,
            };
        }
        if n < tmp.len() && buf.windows(4).any(|w| w == b"\r\n\r\n") {
            continue;
        }
    }
    panic!("incomplete HTTP request");
}

fn find_headers_end(buf: &[u8]) -> Option<usize> {
    buf.windows(4).position(|w| w == b"\r\n\r\n").map(|i| i + 4)
}

fn client_on(base_url: &str) -> Client {
    Client::new("test-key").base_url(base_url).team_id(TEAM)
}

fn exchange(
    status: u16,
    response: &Value,
    call: impl FnOnce(&Client) -> Result<Value, Error>,
) -> (Result<Value, Error>, Recorded) {
    let bytes = serde_json::to_vec(response).unwrap();
    let (url, rx) = serve(status, &bytes);
    let result = call(&client_on(&url));
    (result, rx.recv().unwrap())
}

fn ok(response: &Value, call: impl FnOnce(&Client) -> Result<Value, Error>) -> (Value, Recorded) {
    let (result, recorded) = exchange(200, response, call);
    (result.unwrap(), recorded)
}

#[test]
fn bearer_header_and_base_url_override() {
    let (got, recorded) = ok(&fixture("whoami"), |c| c.users().me());
    assert_eq!(got, fixture("whoami"));
    assert_eq!(recorded.method, "GET");
    assert_eq!(recorded.path, "/api/v1/users/me");
    assert_eq!(recorded.header("authorization"), Some("Bearer test-key"));
}

#[test]
fn emails_send_happy_path() {
    let body = fixture("email_send_request");
    let (got, recorded) = ok(&fixture("email_send_response"), |c| c.emails().send(&body));
    assert_eq!(got, fixture("email_send_response"));
    assert_eq!(recorded.method, "POST");
    assert_eq!(recorded.path, "/api/v1/emails");
    assert_eq!(recorded.json(), body);
    assert_eq!(got["queued"], true);
    assert_eq!(recorded.header("x-capsule-cluster-id"), None);
}

#[test]
fn emails_send_published_template() {
    let body = fixture("email_send_template_request");
    let (got, recorded) = ok(&fixture("email_send_template_response"), |c| {
        c.emails().send(&body)
    });
    assert_eq!(got, fixture("email_send_template_response"));
    assert_eq!(recorded.method, "POST");
    assert_eq!(recorded.path, "/api/v1/emails");
    assert_eq!(recorded.json(), body);
    assert_eq!(recorded.header("x-capsule-cluster-id"), None);
}

#[test]
fn emails_send_pins_cluster() {
    let body = fixture("email_send_request");
    let (got, recorded) = ok(&fixture("email_send_response"), |c| {
        c.emails().send_with(&body, CLUSTER)
    });
    assert_eq!(got, fixture("email_send_response"));
    assert_eq!(recorded.method, "POST");
    assert_eq!(recorded.path, "/api/v1/emails");
    assert_eq!(recorded.header("x-capsule-cluster-id"), Some("NmQpXr"));
}

#[test]
fn cluster_send_idempotency_and_sandbox() {
    let body = fixture("email_send_request");
    let (got, recorded) = ok(&fixture("email_sandbox_response"), |c| {
        c.emails()
            .send_on_cluster(CLUSTER, &body, Some("idem-123"), true)
    });
    assert_eq!(got, fixture("email_sandbox_response"));
    assert_eq!(got["queued"], false);
    assert_eq!(recorded.method, "POST");
    assert_eq!(
        recorded.path,
        format!("/api/v1/teams/{TEAM}/clusters/{CLUSTER}/sends")
    );
    assert_eq!(recorded.header("idempotency-key"), Some("idem-123"));
    let sent = recorded.json();
    assert_eq!(sent["sandbox"], true);
    assert_eq!(sent["from"], body["from"]);
    assert_eq!(sent["to"], body["to"]);
}

#[test]
fn every_catalog_method() {
    let email = fixture("email_send_request");
    let cluster_create = fixture("cluster_create_request");
    let cluster_update = fixture("cluster_update_request");
    let domain_create = fixture("sending_domain_create_request");
    let tenant_create = fixture("tenant_create_request");
    let inbox_create = fixture("inbox_create_request");
    let smtp_create = fixture("smtp_credential_create_request");
    let webhook_create = fixture("webhook_create_request");
    let webhook_update = fixture("webhook_update_request");
    let suppression_create = fixture("suppression_create_request");
    let firewall_update = fixture("firewall_update_request");
    let firewall_entry = fixture("firewall_entry_create_request");
    let cluster_boost = fixture("cluster_boost_request");
    let cluster_extend_boost = fixture("cluster_extend_boost_request");
    let network_create = fixture("network_create_request");
    let network_release = fixture("network_release_request");
    let domain_update = fixture("sending_domain_update_request");
    let template_create = fixture("template_create_request");
    let template_update = fixture("template_update_request");
    let suppression_import = fixture("suppression_import_request");

    let cases: &[(&str, &str, Value, Call)] = &[
        (
            "GET",
            "/api/v1/users/me",
            fixture("whoami"),
            Box::new(|c| c.users().me()),
        ),
        (
            "POST",
            "/api/v1/emails",
            fixture("email_send_response"),
            Box::new({
                let email = email.clone();
                move |c| c.emails().send(&email)
            }),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/clusters/NmQpXr/sends",
            fixture("email_sandbox_response"),
            Box::new({
                let email = email.clone();
                move |c| c.emails().send_on_cluster(CLUSTER, &email, None, false)
            }),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/clusters",
            array("cluster"),
            Box::new(|c| c.clusters().list()),
        ),
        (
            "GET",
            "/api/v1/clusters/NmQpXr",
            fixture("cluster"),
            Box::new(|c| c.clusters().get(CLUSTER)),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/clusters",
            fixture("cluster"),
            Box::new({
                let cluster_create = cluster_create.clone();
                move |c| c.clusters().create(&cluster_create)
            }),
        ),
        (
            "PATCH",
            "/api/v1/clusters/NmQpXr",
            fixture("cluster_updated"),
            Box::new({
                let cluster_update = cluster_update.clone();
                move |c| c.clusters().update(CLUSTER, &cluster_update)
            }),
        ),
        (
            "POST",
            "/api/v1/clusters/NmQpXr/suspend",
            fixture("cluster_suspended"),
            Box::new(|c| c.clusters().suspend(CLUSTER)),
        ),
        (
            "POST",
            "/api/v1/clusters/NmQpXr/resume",
            fixture("cluster"),
            Box::new(|c| c.clusters().resume(CLUSTER)),
        ),
        (
            "DELETE",
            "/api/v1/clusters/NmQpXr",
            fixture("cluster_deprovisioned"),
            Box::new(|c| c.clusters().delete(CLUSTER)),
        ),
        (
            "POST",
            "/api/v1/clusters/NmQpXr/boost",
            fixture("cluster_boosted"),
            Box::new({
                let cluster_boost = cluster_boost.clone();
                move |c| c.clusters().boost(CLUSTER, &cluster_boost)
            }),
        ),
        (
            "POST",
            "/api/v1/clusters/NmQpXr/extend_boost",
            fixture("cluster_boosted"),
            Box::new({
                let cluster_extend_boost = cluster_extend_boost.clone();
                move |c| c.clusters().extend_boost(CLUSTER, &cluster_extend_boost)
            }),
        ),
        (
            "POST",
            "/api/v1/clusters/NmQpXr/cancel_boost",
            fixture("cluster"),
            Box::new(|c| c.clusters().cancel_boost(CLUSTER)),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/network",
            array("network"),
            Box::new(|c| c.network().list()),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/network",
            fixture("network_assigned"),
            Box::new({
                let network_create = network_create.clone();
                move |c| c.network().create(&network_create)
            }),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/network/assign",
            fixture("network_dedicated"),
            Box::new({
                let network_create = network_create.clone();
                move |c| c.network().assign(&network_create)
            }),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/network/unassign",
            fixture("network"),
            Box::new({
                let network_create = network_create.clone();
                move |c| c.network().unassign(&network_create)
            }),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/network/switch",
            fixture("network_assigned"),
            Box::new({
                let network_create = network_create.clone();
                move |c| c.network().switch(&network_create)
            }),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/network/release",
            fixture("network_released"),
            Box::new({
                let network_release = network_release.clone();
                move |c| c.network().release(&network_release)
            }),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/sending_domains",
            array("sending_domain"),
            Box::new(|c| c.sending_domains().list()),
        ),
        (
            "GET",
            "/api/v1/sending_domains/HsVtYk",
            fixture("sending_domain"),
            Box::new(|c| c.sending_domains().get(SENDING_DOMAIN)),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/sending_domains",
            fixture("sending_domain"),
            Box::new({
                let domain_create = domain_create.clone();
                move |c| c.sending_domains().create(&domain_create)
            }),
        ),
        (
            "PATCH",
            "/api/v1/sending_domains/HsVtYk",
            fixture("sending_domain_updated"),
            Box::new({
                let domain_update = domain_update.clone();
                move |c| c.sending_domains().update(SENDING_DOMAIN, &domain_update)
            }),
        ),
        (
            "POST",
            "/api/v1/sending_domains/HsVtYk/refresh",
            fixture("sending_domain"),
            Box::new(|c| c.sending_domains().refresh(SENDING_DOMAIN)),
        ),
        (
            "POST",
            "/api/v1/sending_domains/HsVtYk/verify",
            fixture("sending_domain"),
            Box::new(|c| c.sending_domains().verify(SENDING_DOMAIN)),
        ),
        (
            "POST",
            "/api/v1/sending_domains/HsVtYk/suspend",
            fixture("sending_domain_suspended"),
            Box::new(|c| c.sending_domains().suspend(SENDING_DOMAIN)),
        ),
        (
            "POST",
            "/api/v1/sending_domains/HsVtYk/resume",
            fixture("sending_domain"),
            Box::new(|c| c.sending_domains().resume(SENDING_DOMAIN)),
        ),
        (
            "POST",
            "/api/v1/sending_domains/HsVtYk/make_primary",
            fixture("sending_domain_primary"),
            Box::new(|c| c.sending_domains().make_primary(SENDING_DOMAIN)),
        ),
        (
            "DELETE",
            "/api/v1/sending_domains/HsVtYk",
            fixture("empty"),
            Box::new(|c| c.sending_domains().delete(SENDING_DOMAIN)),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/tenants",
            array("tenant"),
            Box::new(|c| c.tenants().list()),
        ),
        (
            "GET",
            "/api/v1/tenants/WbLcFd",
            fixture("tenant"),
            Box::new(|c| c.tenants().get(TENANT)),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/tenants",
            fixture("tenant"),
            Box::new({
                let tenant_create = tenant_create.clone();
                move |c| c.tenants().create(&tenant_create)
            }),
        ),
        (
            "DELETE",
            "/api/v1/tenants/WbLcFd",
            fixture("empty"),
            Box::new(|c| c.tenants().delete(TENANT)),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/inboxes",
            array("inbox_index"),
            Box::new(|c| c.inboxes().list()),
        ),
        (
            "GET",
            "/api/v1/inboxes/PqRzMn",
            fixture("inbox"),
            Box::new(|c| c.inboxes().get(INBOX)),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/inboxes",
            fixture("inbox"),
            Box::new({
                let inbox_create = inbox_create.clone();
                move |c| c.inboxes().create(&inbox_create)
            }),
        ),
        (
            "POST",
            "/api/v1/inboxes/PqRzMn/verify",
            fixture("inbox_index"),
            Box::new(|c| c.inboxes().verify(INBOX)),
        ),
        (
            "DELETE",
            "/api/v1/inboxes/PqRzMn",
            fixture("inbox_index"),
            Box::new(|c| c.inboxes().delete(INBOX)),
        ),
        (
            "GET",
            "/api/v1/inboxes/PqRzMn/inbound_messages",
            array("message"),
            Box::new(|c| c.messages().list(INBOX)),
        ),
        (
            "GET",
            "/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu",
            fixture("message_show"),
            Box::new(|c| c.messages().get(INBOX, MESSAGE)),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/message_events",
            array("event"),
            Box::new(|c| c.events().list_team()),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/clusters/NmQpXr/message_events",
            array("event"),
            Box::new(|c| c.events().list(CLUSTER)),
        ),
        (
            "GET",
            "/api/v1/message_events/JkLmNp",
            fixture("event"),
            Box::new(|c| c.events().get(EVENT)),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials",
            fixture("smtp_credential_create"),
            Box::new({
                let smtp_create = smtp_create.clone();
                move |c| c.smtp_credentials().create(CLUSTER, &smtp_create)
            }),
        ),
        (
            "DELETE",
            "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq",
            fixture("smtp_credential_deleted"),
            Box::new(|c| c.smtp_credentials().delete(CLUSTER, SMTP_CREDENTIAL)),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/webhook_endpoints",
            array("webhook"),
            Box::new(|c| c.webhooks().list()),
        ),
        (
            "GET",
            "/api/v1/webhook_endpoints/CdFgHj",
            fixture("webhook_show"),
            Box::new(|c| c.webhooks().get(WEBHOOK)),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/webhook_endpoints",
            fixture("webhook_show"),
            Box::new({
                let webhook_create = webhook_create.clone();
                move |c| c.webhooks().create(&webhook_create)
            }),
        ),
        (
            "PATCH",
            "/api/v1/webhook_endpoints/CdFgHj",
            fixture("webhook"),
            Box::new({
                let webhook_update = webhook_update.clone();
                move |c| c.webhooks().update(WEBHOOK, &webhook_update)
            }),
        ),
        (
            "DELETE",
            "/api/v1/webhook_endpoints/CdFgHj",
            fixture("empty"),
            Box::new(|c| c.webhooks().delete(WEBHOOK)),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/templates",
            array("template"),
            Box::new(|c| c.templates().list()),
        ),
        (
            "GET",
            "/api/v1/templates/TpLmQr",
            fixture("template"),
            Box::new(|c| c.templates().get(TEMPLATE)),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/templates",
            fixture("template"),
            Box::new({
                let template_create = template_create.clone();
                move |c| c.templates().create(&template_create)
            }),
        ),
        (
            "PATCH",
            "/api/v1/templates/TpLmQr",
            fixture("template_updated"),
            Box::new({
                let template_update = template_update.clone();
                move |c| c.templates().update(TEMPLATE, &template_update)
            }),
        ),
        (
            "POST",
            "/api/v1/templates/TpLmQr/publish",
            fixture("template"),
            Box::new(|c| c.templates().publish(TEMPLATE)),
        ),
        (
            "POST",
            "/api/v1/templates/TpLmQr/duplicate",
            fixture("template_duplicated"),
            Box::new(|c| c.templates().duplicate(TEMPLATE)),
        ),
        (
            "DELETE",
            "/api/v1/templates/TpLmQr",
            fixture("empty"),
            Box::new(|c| c.templates().delete(TEMPLATE)),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/suppressions",
            array("suppression"),
            Box::new(|c| c.suppressions().list()),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/suppressions",
            fixture("suppression"),
            Box::new({
                let suppression_create = suppression_create.clone();
                move |c| c.suppressions().create(&suppression_create)
            }),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/suppressions/import",
            fixture("suppression_import"),
            Box::new({
                let suppression_import = suppression_import.clone();
                move |c| c.suppressions().import(&suppression_import)
            }),
        ),
        (
            "DELETE",
            "/api/v1/suppressions/YtReWq",
            fixture("empty"),
            Box::new(|c| c.suppressions().delete(SUPPRESSION)),
        ),
        (
            "GET",
            "/api/v1/teams/KjkAJW/firewall",
            fixture("firewall"),
            Box::new(|c| c.firewall().get()),
        ),
        (
            "PATCH",
            "/api/v1/teams/KjkAJW/firewall",
            fixture("firewall"),
            Box::new({
                let firewall_update = firewall_update.clone();
                move |c| c.firewall().update(&firewall_update)
            }),
        ),
        (
            "POST",
            "/api/v1/teams/KjkAJW/firewall_entries",
            fixture("firewall_entry"),
            Box::new({
                let firewall_entry = firewall_entry.clone();
                move |c| c.firewall().add_entry(&firewall_entry)
            }),
        ),
        (
            "DELETE",
            "/api/v1/firewall_entries/BnMkLo",
            fixture("empty"),
            Box::new(|c| c.firewall().delete_entry(FIREWALL_ENTRY)),
        ),
    ];

    for (method, path, response, call) in cases {
        let (got, recorded) = ok(response, |c| call(c));
        assert_eq!(&got, response, "{method} {path} body");
        assert_eq!(recorded.method, *method, "{method} {path} method");
        assert_eq!(recorded.path, *path, "{method} {path} path");
        assert_eq!(
            recorded.header("authorization"),
            Some("Bearer test-key"),
            "{method} {path} auth"
        );
    }

    let (url, rx) = serve(200, b"png-bytes");
    let bytes = client_on(&url)
        .messages()
        .download_attachment(INBOX, MESSAGE, 1)
        .unwrap();
    let recorded = rx.recv().unwrap();
    assert_eq!(bytes, b"png-bytes");
    assert_eq!(recorded.method, "GET");
    assert_eq!(
        recorded.path,
        "/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu/attachments/1"
    );
}

#[test]
fn error_403_and_422_raise() {
    let body_403 = fixture("error_403");
    let (result, _) = exchange(403, &body_403, |c| c.clusters().list());
    let err = result.unwrap_err();
    assert_eq!(err.error.as_deref(), Some("cluster_not_ready"));
    assert_eq!(err.field.as_deref(), Some("cluster"));
    assert_eq!(err.message, "No sending-ready cluster on this team");

    let body_422 = fixture("error_422");
    let email = fixture("email_send_request");
    let (result, _) = exchange(422, &body_422, |c| c.emails().send(&email));
    let err = result.unwrap_err();
    assert_eq!(err.error.as_deref(), Some("invalid"));
    assert_eq!(err.field.as_deref(), Some("from"));
    assert_eq!(err.message, "From domain is not verified");
}

#[test]
fn webhooks_verify_accept_and_reject() {
    let fixture = fixture("webhook_verify");
    let secret = fixture["secret"].as_str().unwrap();
    let timestamp = fixture["timestamp"].as_str().unwrap();
    let body = fixture["body"].as_str().unwrap();
    let signature = fixture["signature"].as_str().unwrap();

    assert!(webhooks::verify(
        secret,
        timestamp,
        body.as_bytes(),
        signature
    ));
    assert!(webhooks::verify(
        secret,
        timestamp,
        body.as_bytes(),
        signature.strip_prefix("sha256=").unwrap()
    ));
    assert!(!webhooks::verify(
        secret,
        timestamp,
        body.as_bytes(),
        "sha256=00"
    ));
    assert!(!webhooks::verify(secret, timestamp, b"tampered", signature));
}

#[test]
fn smtp_password_present_on_create_absent_on_delete() {
    let body = fixture("smtp_credential_create_request");
    let (created, _) = ok(&fixture("smtp_credential_create"), |c| {
        c.smtp_credentials().create(CLUSTER, &body)
    });
    assert_eq!(created["password"], "once-only-password");

    let (deleted, _) = ok(&fixture("smtp_credential_deleted"), |c| {
        c.smtp_credentials().delete(CLUSTER, SMTP_CREDENTIAL)
    });
    assert!(deleted.get("password").is_none());
}

#[test]
fn webhook_secret_omitted_on_list_and_update_present_on_get_and_create() {
    let (listed, _) = ok(&array("webhook"), |c| c.webhooks().list());
    assert!(listed[0].get("secret").is_none());

    let (shown, _) = ok(&fixture("webhook_show"), |c| c.webhooks().get(WEBHOOK));
    assert_eq!(shown["secret"], "hex-secret");

    let body = fixture("webhook_create_request");
    let (created, _) = ok(&fixture("webhook_show"), |c| c.webhooks().create(&body));
    assert_eq!(created["secret"], "hex-secret");

    let update = fixture("webhook_update_request");
    let (updated, _) = ok(&fixture("webhook"), |c| {
        c.webhooks().update(WEBHOOK, &update)
    });
    assert_eq!(updated, fixture("webhook"));
    assert!(updated.get("secret").is_none());
}

#[test]
fn missing_team_id_raises() {
    let client = Client::new("test-key");
    let err = client.clusters().list().unwrap_err();
    assert_eq!(err.error.as_deref(), Some("missing_team_id"));
    assert_eq!(err.field.as_deref(), Some("team_id"));
    assert!(!err.message.is_empty());
}

type Call = Box<dyn Fn(&Client) -> Result<Value, Error>>;

struct Case {
    method: &'static str,
    path: &'static str,
    request: Option<Value>,
    response: Value,
    call: Call,
}

fn case(
    method: &'static str,
    path: &'static str,
    request: Option<&str>,
    response: Value,
    call: impl Fn(&Client, Option<&Value>) -> Result<Value, Error> + 'static,
) -> Case {
    let request = request.map(fixture);
    let body = request.clone();
    Case {
        method,
        path,
        request,
        response,
        call: Box::new(move |c| call(c, body.as_ref())),
    }
}

#[test]
fn every_full_catalog_method() {
    let cases = vec![
        case(
            "POST",
            "/api/v1/emails/bulk",
            Some("bulk_send_request"),
            fixture("bulk_send_accepted"),
            |c, b| c.emails().send_bulk(b.unwrap()),
        ),
        case(
            "GET",
            "/api/v1/emails/bulk?reference=invites-2026-11-28",
            None,
            fixture("bulk_send_list"),
            |c, _| c.emails().list_bulk(Some("invites-2026-11-28")),
        ),
        case(
            "GET",
            "/api/v1/emails/bulk",
            None,
            fixture("bulk_send_list"),
            |c, _| c.emails().list_bulk(None),
        ),
        case(
            "GET",
            "/api/v1/emails/bulk/bLkSnD",
            None,
            fixture("bulk_send"),
            |c, _| c.emails().get_bulk(BULK_SEND),
        ),
        case(
            "POST",
            "/api/v1/clusters/NmQpXr/reactivate",
            None,
            fixture("cluster_reactivated"),
            |c, _| c.clusters().reactivate(CLUSTER),
        ),
        case(
            "PATCH",
            "/api/v1/clusters/NmQpXr/auto_boost",
            Some("cluster_auto_boost_request"),
            fixture("cluster_auto_boost"),
            |c, b| c.clusters().set_auto_boost(CLUSTER, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/teams/KjkAJW/network/warmup",
            Some("network_warmup_request"),
            fixture("network_warmup"),
            |c, b| c.network().warmup(b.unwrap()),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/ip_pools?classification=bulk",
            None,
            fixture("ip_pool_list"),
            |c, _| c.ip_pools().list(Some("bulk")),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/ip_pools",
            None,
            fixture("ip_pool_list"),
            |c, _| c.ip_pools().list(None),
        ),
        case(
            "GET",
            "/api/v1/ip_pools/PoOlIp",
            None,
            fixture("ip_pool"),
            |c, _| c.ip_pools().get(IP_POOL),
        ),
        case(
            "POST",
            "/api/v1/teams/KjkAJW/ip_pools",
            Some("ip_pool_create_request"),
            fixture("ip_pool_created"),
            |c, b| c.ip_pools().create(b.unwrap()),
        ),
        case(
            "PATCH",
            "/api/v1/ip_pools/PoOlIp",
            Some("ip_pool_update_request"),
            fixture("ip_pool_updated"),
            |c, b| c.ip_pools().update(IP_POOL, b.unwrap()),
        ),
        case(
            "DELETE",
            "/api/v1/ip_pools/PoOlIp",
            None,
            fixture("ip_pool_deleted"),
            |c, _| c.ip_pools().delete(IP_POOL),
        ),
        case(
            "POST",
            "/api/v1/ip_pools/PoOlIp/add_ip",
            Some("ip_pool_add_ip_request"),
            fixture("ip_pool_ip_added"),
            |c, b| c.ip_pools().add_ip(IP_POOL, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/ip_pools/PoOlIp/remove_ip",
            Some("ip_pool_remove_ip_request"),
            fixture("ip_pool_ip_removed"),
            |c, b| c.ip_pools().remove_ip(IP_POOL, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/ip_pools/PoOlIp/attach",
            Some("ip_pool_attach_request"),
            fixture("ip_pool_attached"),
            |c, b| c.ip_pools().attach(IP_POOL, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/ip_pools/PoOlIp/detach",
            Some("ip_pool_attach_request"),
            fixture("ip_pool_detached"),
            |c, b| c.ip_pools().detach(IP_POOL, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/sending_domains/HsVtYk/flush_queue",
            None,
            fixture("sending_domain_flushed"),
            |c, _| c.sending_domains().flush_queue(SENDING_DOMAIN),
        ),
        case(
            "POST",
            "/api/v1/sending_domains/HsVtYk/move",
            Some("sending_domain_move_request"),
            fixture("sending_domain_moved"),
            |c, b| c.sending_domains().move_to(SENDING_DOMAIN, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/sending_domains/HsVtYk/can_i_send_this",
            None,
            fixture("can_i_send_this_started"),
            |c, _| c.sending_domains().can_i_send_this(SENDING_DOMAIN),
        ),
        case(
            "GET",
            "/api/v1/sending_domains/HsVtYk/can_i_send_this?token=tok_cist",
            None,
            fixture("can_i_send_this_ready"),
            |c, _| {
                c.sending_domains()
                    .can_i_send_this_result(SENDING_DOMAIN, "tok_cist")
            },
        ),
        case(
            "PATCH",
            "/api/v1/tenants/WbLcFd",
            Some("tenant_update_request"),
            fixture("tenant_updated"),
            |c, b| c.tenants().update(TENANT, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/tenants/WbLcFd/suspend",
            None,
            fixture("tenant_suspended"),
            |c, _| c.tenants().suspend(TENANT),
        ),
        case(
            "POST",
            "/api/v1/tenants/WbLcFd/resume",
            None,
            fixture("tenant_resumed"),
            |c, _| c.tenants().resume(TENANT),
        ),
        case(
            "PATCH",
            "/api/v1/inboxes/PqRzMn",
            Some("inbox_update_request"),
            fixture("inbox_updated"),
            |c, b| c.inboxes().update(INBOX, b.unwrap()),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/outbound_messages?q=receipt&before=OuTbMs&limit=50",
            None,
            fixture("outbound_message_list"),
            |c, _| {
                c.outbound_messages().list(&OutboundMessageListQuery {
                    q: Some("receipt".into()),
                    before: Some(OUTBOUND_MESSAGE.into()),
                    limit: Some(50),
                })
            },
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/outbound_messages",
            None,
            fixture("outbound_message_list"),
            |c, _| c.outbound_messages().list(&Default::default()),
        ),
        case(
            "GET",
            "/api/v1/outbound_messages/OuTbMs",
            None,
            fixture("outbound_message"),
            |c, _| c.outbound_messages().get(OUTBOUND_MESSAGE),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/outbound_retention",
            None,
            fixture("outbound_retention"),
            |c, _| c.outbound_retention().get(),
        ),
        case(
            "PATCH",
            "/api/v1/teams/KjkAJW/outbound_retention",
            Some("outbound_retention_update_request"),
            fixture("outbound_retention_updated"),
            |c, b| c.outbound_retention().update(b.unwrap()),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/dkim_signing",
            None,
            fixture("dkim_signing"),
            |c, _| c.dkim_signing().get(),
        ),
        case(
            "PATCH",
            "/api/v1/teams/KjkAJW/dkim_signing",
            Some("dkim_signing_update_request"),
            fixture("dkim_signing_updated"),
            |c, b| c.dkim_signing().update(b.unwrap()),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/recipients?email=dest%40example.com",
            None,
            fixture("recipient"),
            |c, _| c.recipients().get("dest@example.com"),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/analytics?since=2026-09-15T12%3A00%3A00Z&until=2026-09-16T12%3A00%3A00Z&dimension=mx_provider&min_processed=10&compare=true&compare_since=2026-09-14T12%3A00%3A00Z&compare_until=2026-09-15T12%3A00%3A00Z",
            None,
            fixture("analytics"),
            |c, _| {
                c.analytics().get(&AnalyticsQuery {
                    since: Some("2026-09-15T12:00:00Z".into()),
                    until: Some("2026-09-16T12:00:00Z".into()),
                    dimension: Some("mx_provider".into()),
                    min_processed: Some(10),
                    compare: Some(true),
                    compare_since: Some("2026-09-14T12:00:00Z".into()),
                    compare_until: Some("2026-09-15T12:00:00Z".into()),
                })
            },
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/analytics?dimension=mx_provider&compare=false",
            None,
            fixture("analytics"),
            |c, _| {
                c.analytics().get(&AnalyticsQuery {
                    dimension: Some("mx_provider".into()),
                    compare: Some(false),
                    ..Default::default()
                })
            },
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/status",
            None,
            fixture("status"),
            |c, _| c.status().get(),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/planned_sends",
            None,
            fixture("planned_send_list"),
            |c, _| c.planned_sends().list(),
        ),
        case(
            "GET",
            "/api/v1/planned_sends/PlAnSd",
            None,
            fixture("planned_send"),
            |c, _| c.planned_sends().get(PLANNED_SEND),
        ),
        case(
            "POST",
            "/api/v1/teams/KjkAJW/planned_sends",
            Some("planned_send_create_request"),
            fixture("planned_send_created"),
            |c, b| c.planned_sends().create(b.unwrap()),
        ),
        case(
            "DELETE",
            "/api/v1/planned_sends/PlAnSd",
            None,
            fixture("planned_send_cancelled"),
            |c, _| c.planned_sends().cancel(PLANNED_SEND),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/support_tickets?all=true",
            None,
            fixture("support_ticket_list"),
            |c, _| c.support_tickets().list(Some(true)),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/support_tickets",
            None,
            fixture("support_ticket_list"),
            |c, _| c.support_tickets().list(None),
        ),
        case(
            "GET",
            "/api/v1/support_tickets/SuPtKt",
            None,
            fixture("support_ticket"),
            |c, _| c.support_tickets().get(SUPPORT_TICKET),
        ),
        case(
            "POST",
            "/api/v1/teams/KjkAJW/support_tickets",
            Some("support_ticket_create_request"),
            fixture("support_ticket_created"),
            |c, b| c.support_tickets().create(b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/support_tickets/SuPtKt/reply",
            Some("support_ticket_reply_request"),
            fixture("support_ticket_replied"),
            |c, b| c.support_tickets().reply(SUPPORT_TICKET, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq/enable",
            None,
            fixture("smtp_credential_enabled"),
            |c, _| c.smtp_credentials().enable(CLUSTER, SMTP_CREDENTIAL),
        ),
        case(
            "POST",
            "/api/v1/webhook_endpoints/CdFgHj/send_test",
            None,
            fixture("webhook_send_test"),
            |c, _| c.webhooks().send_test(WEBHOOK),
        ),
        case(
            "POST",
            "/api/v1/teams/KjkAJW/suppressions/bulk_delete",
            Some("suppression_bulk_delete_request"),
            fixture("suppression_bulk_delete"),
            |c, b| c.suppressions().bulk_delete(b.unwrap()),
        ),
        case(
            "GET",
            "/api/v1/teams/KjkAJW/shield_sites",
            None,
            fixture("shield_site_list"),
            |c, _| c.shield_sites().list(),
        ),
        case(
            "GET",
            "/api/v1/shield_sites/ShLdSt",
            None,
            fixture("shield_site"),
            |c, _| c.shield_sites().get(SHIELD_SITE),
        ),
        case(
            "POST",
            "/api/v1/teams/KjkAJW/shield_sites",
            Some("shield_site_create_request"),
            fixture("shield_site_created"),
            |c, b| c.shield_sites().create(b.unwrap()),
        ),
        case(
            "PATCH",
            "/api/v1/shield_sites/ShLdSt",
            Some("shield_site_update_request"),
            fixture("shield_site_updated"),
            |c, b| c.shield_sites().update(SHIELD_SITE, b.unwrap()),
        ),
        case(
            "POST",
            "/api/v1/shield_sites/ShLdSt/rotate_secret",
            None,
            fixture("shield_site_rotated"),
            |c, _| c.shield_sites().rotate_secret(SHIELD_SITE),
        ),
        case(
            "DELETE",
            "/api/v1/shield_sites/ShLdSt",
            None,
            fixture("empty"),
            |c, _| c.shield_sites().delete(SHIELD_SITE),
        ),
    ];

    for Case {
        method,
        path,
        request,
        response,
        call,
    } in &cases
    {
        let (got, recorded) = ok(response, |c| call(c));
        assert_eq!(&got, response, "{method} {path} body");
        assert_eq!(recorded.method, *method, "{method} {path} method");
        assert_eq!(recorded.path, *path, "{method} {path} path");
        assert_eq!(
            recorded.header("authorization"),
            Some("Bearer test-key"),
            "{method} {path} auth"
        );
        match request {
            Some(expected) => assert_eq!(&recorded.json(), expected, "{method} {path} request"),
            None => assert!(recorded.body.is_empty(), "{method} {path} empty request"),
        }
    }
}

#[test]
fn emails_send_bulk_pins_cluster_without_idempotency_key() {
    let body = fixture("bulk_send_request");
    let (got, recorded) = ok(&fixture("bulk_send_accepted"), |c| {
        c.emails().send_bulk_with(&body, CLUSTER)
    });
    assert_eq!(got, fixture("bulk_send_accepted"));
    assert_eq!(recorded.method, "POST");
    assert_eq!(recorded.path, "/api/v1/emails/bulk");
    assert_eq!(recorded.json(), body);
    assert_eq!(recorded.header("x-capsule-cluster-id"), Some("NmQpXr"));
    assert_eq!(recorded.header("idempotency-key"), None);

    let (_, recorded) = ok(&fixture("bulk_send_accepted"), |c| {
        c.emails().send_bulk(&body)
    });
    assert_eq!(recorded.header("x-capsule-cluster-id"), None);
    assert_eq!(recorded.header("idempotency-key"), None);
}

#[test]
fn outbound_message_raw_and_attachment() {
    let raw = "From: hello@mail.example.com\r\nSubject: Your receipt\r\n\r\nhello\r\n";
    let (url, rx) = serve(200, raw.as_bytes());
    let got = client_on(&url)
        .outbound_messages()
        .raw(OUTBOUND_MESSAGE)
        .unwrap();
    let recorded = rx.recv().unwrap();
    assert_eq!(got, raw);
    assert_eq!(recorded.method, "GET");
    assert_eq!(recorded.path, "/api/v1/outbound_messages/OuTbMs/raw");

    let (url, rx) = serve(200, b"pdf-bytes");
    let bytes = client_on(&url)
        .outbound_messages()
        .download_attachment(OUTBOUND_MESSAGE, 1)
        .unwrap();
    let recorded = rx.recv().unwrap();
    assert_eq!(bytes, b"pdf-bytes");
    assert_eq!(recorded.method, "GET");
    assert_eq!(
        recorded.path,
        "/api/v1/outbound_messages/OuTbMs/attachments/1"
    );
}
