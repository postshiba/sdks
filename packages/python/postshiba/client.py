import hashlib
import hmac
import json
import urllib.error
import urllib.parse
import urllib.request


class Error(Exception):
    def __init__(self, error=None, field=None, message=None):
        self.error = error
        self.field = field
        self.message = message
        super().__init__(message or error or "request failed")


class PostShiba:
    def __init__(self, api_key, base_url=None, team_id=None):
        self.api_key = api_key
        self.base_url = (base_url or "https://app.postshiba.com").rstrip("/")
        self.team_id = team_id
        self.users = _Users(self)
        self.emails = _Emails(self)
        self.clusters = _Clusters(self)
        self.network = _Network(self)
        self.sending_domains = _SendingDomains(self)
        self.tenants = _Tenants(self)
        self.inboxes = _Inboxes(self)
        self.messages = _Messages(self)
        self.events = _Events(self)
        self.smtp_credentials = _SmtpCredentials(self)
        self.webhooks = _Webhooks(self)
        self.templates = _Templates(self)
        self.suppressions = _Suppressions(self)
        self.firewall = _Firewall(self)
        self.ip_pools = _IpPools(self)
        self.outbound_messages = _OutboundMessages(self)
        self.outbound_retention = _OutboundRetention(self)
        self.dkim_signing = _DkimSigning(self)
        self.recipients = _Recipients(self)
        self.analytics = _Analytics(self)
        self.status = _Status(self)
        self.planned_sends = _PlannedSends(self)
        self.support_tickets = _SupportTickets(self)
        self.shield_sites = _ShieldSites(self)

    def _require_team_id(self):
        if self.team_id is None:
            raise Error(error="missing_team_id", field="team_id", message="team_id is required")
        return self.team_id

    def request(self, method, path, body=None, headers=None, binary=False, query=None, text=False):
        url = self.base_url + path
        query_string = _encode_query(query)
        if query_string:
            url += "?" + query_string
        data = None if body is None else json.dumps(body).encode("utf-8")
        req_headers = {
            "Authorization": "Bearer %s" % self.api_key,
            "Accept": "application/json",
        }
        if data is not None:
            req_headers["Content-Type"] = "application/json"
        if headers:
            req_headers.update(headers)
        req = urllib.request.Request(url, data=data, method=method)
        req.headers.update(req_headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                raw = resp.read()
        except urllib.error.HTTPError as exc:
            raw = exc.read()
            payload = {}
            if raw:
                try:
                    payload = json.loads(raw.decode("utf-8"))
                except ValueError:
                    payload = {"message": raw.decode("utf-8", errors="replace")}
            raise Error(
                error=payload.get("error"),
                field=payload.get("field"),
                message=payload.get("message"),
            ) from exc
        if binary:
            return raw
        if text:
            return raw.decode("utf-8", errors="replace")
        if not raw:
            return {}
        return json.loads(raw.decode("utf-8"))


def _encode_query(query):
    if not query:
        return ""
    pairs = []
    for key, value in query.items():
        if value is None:
            continue
        if isinstance(value, bool):
            value = "true" if value else "false"
        pairs.append((key, value))
    return urllib.parse.urlencode(pairs)


def _require(value, name):
    if value is None or value == "":
        raise Error(error="missing_parameter", field=name, message="%s is required" % name)
    return value


class _Users:
    def __init__(self, client):
        self._client = client

    def me(self):
        return self._client.request("GET", "/api/v1/users/me")


class _Emails:
    def __init__(self, client):
        self._client = client

    def send(self, body, cluster_id=None):
        headers = None
        if cluster_id is not None and cluster_id != "":
            headers = {"X-Capsule-Cluster-Id": str(cluster_id)}
        return self._client.request("POST", "/api/v1/emails", body=body, headers=headers)

    def send_on_cluster(self, cluster_id, body, idempotency_key=None, sandbox=False):
        payload = dict(body)
        if sandbox:
            payload["sandbox"] = True
        headers = {}
        if idempotency_key is not None:
            headers["Idempotency-Key"] = idempotency_key
        path = "/api/v1/teams/%s/clusters/%s/sends" % (self._client._require_team_id(), cluster_id)
        return self._client.request("POST", path, body=payload, headers=headers or None)

    def send_bulk(self, body, cluster_id=None):
        headers = None
        if cluster_id is not None and cluster_id != "":
            headers = {"X-Capsule-Cluster-Id": str(cluster_id)}
        return self._client.request("POST", "/api/v1/emails/bulk", body=body, headers=headers)

    def list_bulk(self, reference=None):
        return self._client.request("GET", "/api/v1/emails/bulk", query={"reference": reference})

    def get_bulk(self, id):
        return self._client.request("GET", "/api/v1/emails/bulk/%s" % id)


class _Clusters:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request("GET", "/api/v1/teams/%s/clusters" % self._client._require_team_id())

    def get(self, id):
        return self._client.request("GET", "/api/v1/clusters/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/clusters" % self._client._require_team_id(), body=body
        )

    def update(self, id, body):
        return self._client.request("PATCH", "/api/v1/clusters/%s" % id, body=body)

    def suspend(self, id):
        return self._client.request("POST", "/api/v1/clusters/%s/suspend" % id)

    def resume(self, id):
        return self._client.request("POST", "/api/v1/clusters/%s/resume" % id)

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/clusters/%s" % id)

    def boost(self, id, body):
        return self._client.request("POST", "/api/v1/clusters/%s/boost" % id, body=body)

    def extend_boost(self, id, body):
        return self._client.request("POST", "/api/v1/clusters/%s/extend_boost" % id, body=body)

    def cancel_boost(self, id):
        return self._client.request("POST", "/api/v1/clusters/%s/cancel_boost" % id)

    def reactivate(self, id):
        return self._client.request("POST", "/api/v1/clusters/%s/reactivate" % id)

    def set_auto_boost(self, id, body):
        return self._client.request("PATCH", "/api/v1/clusters/%s/auto_boost" % id, body=body)


class _Network:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request("GET", "/api/v1/teams/%s/network" % self._client._require_team_id())

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/network" % self._client._require_team_id(), body=body
        )

    def assign(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/network/assign" % self._client._require_team_id(), body=body
        )

    def unassign(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/network/unassign" % self._client._require_team_id(), body=body
        )

    def switch(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/network/switch" % self._client._require_team_id(), body=body
        )

    def release(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/network/release" % self._client._require_team_id(), body=body
        )

    def warmup(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/network/warmup" % self._client._require_team_id(), body=body
        )


class _SendingDomains:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request(
            "GET", "/api/v1/teams/%s/sending_domains" % self._client._require_team_id()
        )

    def get(self, id):
        return self._client.request("GET", "/api/v1/sending_domains/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST",
            "/api/v1/teams/%s/sending_domains" % self._client._require_team_id(),
            body=body,
        )

    def update(self, id, body):
        return self._client.request("PATCH", "/api/v1/sending_domains/%s" % id, body=body)

    def refresh(self, id):
        return self._client.request("POST", "/api/v1/sending_domains/%s/refresh" % id)

    def verify(self, id):
        return self._client.request("POST", "/api/v1/sending_domains/%s/verify" % id)

    def suspend(self, id):
        return self._client.request("POST", "/api/v1/sending_domains/%s/suspend" % id)

    def resume(self, id):
        return self._client.request("POST", "/api/v1/sending_domains/%s/resume" % id)

    def make_primary(self, id):
        return self._client.request("POST", "/api/v1/sending_domains/%s/make_primary" % id)

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/sending_domains/%s" % id)

    def flush_queue(self, id):
        return self._client.request("POST", "/api/v1/sending_domains/%s/flush_queue" % id)

    def move(self, id, body):
        return self._client.request("POST", "/api/v1/sending_domains/%s/move" % id, body=body)

    def can_i_send_this(self, id):
        return self._client.request("POST", "/api/v1/sending_domains/%s/can_i_send_this" % id)

    def can_i_send_this_result(self, id, token):
        return self._client.request(
            "GET",
            "/api/v1/sending_domains/%s/can_i_send_this" % id,
            query={"token": _require(token, "token")},
        )


class _Tenants:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request("GET", "/api/v1/teams/%s/tenants" % self._client._require_team_id())

    def get(self, id):
        return self._client.request("GET", "/api/v1/tenants/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/tenants" % self._client._require_team_id(), body=body
        )

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/tenants/%s" % id)

    def update(self, id, body):
        return self._client.request("PATCH", "/api/v1/tenants/%s" % id, body=body)

    def suspend(self, id):
        return self._client.request("POST", "/api/v1/tenants/%s/suspend" % id)

    def resume(self, id):
        return self._client.request("POST", "/api/v1/tenants/%s/resume" % id)


class _Inboxes:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request("GET", "/api/v1/teams/%s/inboxes" % self._client._require_team_id())

    def get(self, id):
        return self._client.request("GET", "/api/v1/inboxes/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/inboxes" % self._client._require_team_id(), body=body
        )

    def verify(self, id):
        return self._client.request("POST", "/api/v1/inboxes/%s/verify" % id)

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/inboxes/%s" % id)

    def update(self, id, body):
        return self._client.request("PATCH", "/api/v1/inboxes/%s" % id, body=body)


class _Messages:
    def __init__(self, client):
        self._client = client

    def list(self, inbox_id):
        return self._client.request("GET", "/api/v1/inboxes/%s/inbound_messages" % inbox_id)

    def get(self, inbox_id, id):
        return self._client.request("GET", "/api/v1/inboxes/%s/inbound_messages/%s" % (inbox_id, id))

    def download_attachment(self, inbox_id, id, index):
        path = "/api/v1/inboxes/%s/inbound_messages/%s/attachments/%s" % (inbox_id, id, index)
        return self._client.request("GET", path, binary=True)


class _Events:
    def __init__(self, client):
        self._client = client

    def list_team(self):
        return self._client.request(
            "GET", "/api/v1/teams/%s/message_events" % self._client._require_team_id()
        )

    def list(self, cluster_id):
        path = "/api/v1/teams/%s/clusters/%s/message_events" % (
            self._client._require_team_id(),
            cluster_id,
        )
        return self._client.request("GET", path)

    def get(self, id):
        return self._client.request("GET", "/api/v1/message_events/%s" % id)


class _SmtpCredentials:
    def __init__(self, client):
        self._client = client

    def create(self, cluster_id, body):
        path = "/api/v1/teams/%s/clusters/%s/smtp_credentials" % (
            self._client._require_team_id(),
            cluster_id,
        )
        return self._client.request("POST", path, body=body)

    def delete(self, cluster_id, id):
        path = "/api/v1/teams/%s/clusters/%s/smtp_credentials/%s" % (
            self._client._require_team_id(),
            cluster_id,
            id,
        )
        return self._client.request("DELETE", path)

    def enable(self, cluster_id, id):
        path = "/api/v1/teams/%s/clusters/%s/smtp_credentials/%s/enable" % (
            self._client._require_team_id(),
            cluster_id,
            id,
        )
        return self._client.request("POST", path)


class _Webhooks:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request(
            "GET", "/api/v1/teams/%s/webhook_endpoints" % self._client._require_team_id()
        )

    def get(self, id):
        return self._client.request("GET", "/api/v1/webhook_endpoints/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST",
            "/api/v1/teams/%s/webhook_endpoints" % self._client._require_team_id(),
            body=body,
        )

    def update(self, id, body):
        return self._client.request("PATCH", "/api/v1/webhook_endpoints/%s" % id, body=body)

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/webhook_endpoints/%s" % id)

    def send_test(self, id):
        return self._client.request("POST", "/api/v1/webhook_endpoints/%s/send_test" % id)

    def verify(self, raw_body, signature, timestamp, secret):
        if signature is None or timestamp is None or secret is None:
            return False
        provided = signature
        if isinstance(provided, bytes):
            provided = provided.decode("utf-8")
        if provided.startswith("sha256="):
            provided = provided[7:]
        if isinstance(raw_body, bytes):
            raw_body = raw_body.decode("utf-8")
        key = secret.encode("utf-8") if isinstance(secret, str) else secret
        digest = hmac.new(key, ("%s.%s" % (timestamp, raw_body)).encode("utf-8"), hashlib.sha256).hexdigest()
        if len(provided) != len(digest):
            return False
        return hmac.compare_digest(digest, provided)


class _Templates:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request(
            "GET", "/api/v1/teams/%s/templates" % self._client._require_team_id()
        )

    def get(self, id):
        return self._client.request("GET", "/api/v1/templates/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/templates" % self._client._require_team_id(), body=body
        )

    def update(self, id, body):
        return self._client.request("PATCH", "/api/v1/templates/%s" % id, body=body)

    def publish(self, id):
        return self._client.request("POST", "/api/v1/templates/%s/publish" % id)

    def duplicate(self, id):
        return self._client.request("POST", "/api/v1/templates/%s/duplicate" % id)

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/templates/%s" % id)


class _Suppressions:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request(
            "GET", "/api/v1/teams/%s/suppressions" % self._client._require_team_id()
        )

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/suppressions" % self._client._require_team_id(), body=body
        )

    def import_(self, body):
        return self._client.request(
            "POST",
            "/api/v1/teams/%s/suppressions/import" % self._client._require_team_id(),
            body=body,
        )

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/suppressions/%s" % id)

    def bulk_delete(self, body):
        return self._client.request(
            "POST",
            "/api/v1/teams/%s/suppressions/bulk_delete" % self._client._require_team_id(),
            body=body,
        )


class _Firewall:
    def __init__(self, client):
        self._client = client

    def get(self):
        return self._client.request("GET", "/api/v1/teams/%s/firewall" % self._client._require_team_id())

    def update(self, body):
        return self._client.request(
            "PATCH", "/api/v1/teams/%s/firewall" % self._client._require_team_id(), body=body
        )

    def add_entry(self, body):
        return self._client.request(
            "POST",
            "/api/v1/teams/%s/firewall_entries" % self._client._require_team_id(),
            body=body,
        )

    def delete_entry(self, id):
        return self._client.request("DELETE", "/api/v1/firewall_entries/%s" % id)


class _IpPools:
    def __init__(self, client):
        self._client = client

    def list(self, classification=None):
        return self._client.request(
            "GET",
            "/api/v1/teams/%s/ip_pools" % self._client._require_team_id(),
            query={"classification": classification},
        )

    def get(self, id):
        return self._client.request("GET", "/api/v1/ip_pools/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/ip_pools" % self._client._require_team_id(), body=body
        )

    def update(self, id, body):
        return self._client.request("PATCH", "/api/v1/ip_pools/%s" % id, body=body)

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/ip_pools/%s" % id)

    def add_ip(self, id, body):
        return self._client.request("POST", "/api/v1/ip_pools/%s/add_ip" % id, body=body)

    def remove_ip(self, id, body):
        return self._client.request("POST", "/api/v1/ip_pools/%s/remove_ip" % id, body=body)

    def attach(self, id, body):
        return self._client.request("POST", "/api/v1/ip_pools/%s/attach" % id, body=body)

    def detach(self, id, body):
        return self._client.request("POST", "/api/v1/ip_pools/%s/detach" % id, body=body)


class _OutboundMessages:
    def __init__(self, client):
        self._client = client

    def list(self, q=None, before=None, limit=None):
        return self._client.request(
            "GET",
            "/api/v1/teams/%s/outbound_messages" % self._client._require_team_id(),
            query={"q": q, "before": before, "limit": limit},
        )

    def get(self, id):
        return self._client.request("GET", "/api/v1/outbound_messages/%s" % id)

    def raw(self, id):
        return self._client.request("GET", "/api/v1/outbound_messages/%s/raw" % id, text=True)

    def download_attachment(self, id, index):
        path = "/api/v1/outbound_messages/%s/attachments/%s" % (id, index)
        return self._client.request("GET", path, binary=True)


class _OutboundRetention:
    def __init__(self, client):
        self._client = client

    def get(self):
        return self._client.request(
            "GET", "/api/v1/teams/%s/outbound_retention" % self._client._require_team_id()
        )

    def update(self, body):
        return self._client.request(
            "PATCH", "/api/v1/teams/%s/outbound_retention" % self._client._require_team_id(), body=body
        )


class _DkimSigning:
    def __init__(self, client):
        self._client = client

    def get(self):
        return self._client.request("GET", "/api/v1/teams/%s/dkim_signing" % self._client._require_team_id())

    def update(self, body):
        return self._client.request(
            "PATCH", "/api/v1/teams/%s/dkim_signing" % self._client._require_team_id(), body=body
        )


class _Recipients:
    def __init__(self, client):
        self._client = client

    def get(self, email):
        return self._client.request(
            "GET",
            "/api/v1/teams/%s/recipients" % self._client._require_team_id(),
            query={"email": _require(email, "email")},
        )


class _Analytics:
    def __init__(self, client):
        self._client = client

    def get(
        self,
        since=None,
        until=None,
        dimension=None,
        min_processed=None,
        compare=None,
        compare_since=None,
        compare_until=None,
    ):
        return self._client.request(
            "GET",
            "/api/v1/teams/%s/analytics" % self._client._require_team_id(),
            query={
                "since": since,
                "until": until,
                "dimension": dimension,
                "min_processed": min_processed,
                "compare": compare,
                "compare_since": compare_since,
                "compare_until": compare_until,
            },
        )


class _Status:
    def __init__(self, client):
        self._client = client

    def get(self):
        return self._client.request("GET", "/api/v1/teams/%s/status" % self._client._require_team_id())


class _PlannedSends:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request(
            "GET", "/api/v1/teams/%s/planned_sends" % self._client._require_team_id()
        )

    def get(self, id):
        return self._client.request("GET", "/api/v1/planned_sends/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/planned_sends" % self._client._require_team_id(), body=body
        )

    def cancel(self, id):
        return self._client.request("DELETE", "/api/v1/planned_sends/%s" % id)


class _SupportTickets:
    def __init__(self, client):
        self._client = client

    def list(self, all=None):
        return self._client.request(
            "GET",
            "/api/v1/teams/%s/support_tickets" % self._client._require_team_id(),
            query={"all": all},
        )

    def get(self, id):
        return self._client.request("GET", "/api/v1/support_tickets/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/support_tickets" % self._client._require_team_id(), body=body
        )

    def reply(self, id, body):
        return self._client.request("POST", "/api/v1/support_tickets/%s/reply" % id, body=body)


class _ShieldSites:
    def __init__(self, client):
        self._client = client

    def list(self):
        return self._client.request(
            "GET", "/api/v1/teams/%s/shield_sites" % self._client._require_team_id()
        )

    def get(self, id):
        return self._client.request("GET", "/api/v1/shield_sites/%s" % id)

    def create(self, body):
        return self._client.request(
            "POST", "/api/v1/teams/%s/shield_sites" % self._client._require_team_id(), body=body
        )

    def update(self, id, body):
        return self._client.request("PATCH", "/api/v1/shield_sites/%s" % id, body=body)

    def rotate_secret(self, id):
        return self._client.request("POST", "/api/v1/shield_sites/%s/rotate_secret" % id)

    def delete(self, id):
        return self._client.request("DELETE", "/api/v1/shield_sites/%s" % id)
