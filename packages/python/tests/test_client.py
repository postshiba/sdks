import pytest

from postshiba import Error, PostShiba

from .conftest import client, last_request, load_fixture, request_json, set_bytes, set_json


def test_bearer_header_and_base_url(http):
    set_json(http, load_fixture("whoami"))
    result = client().users.me()
    req = last_request(http)
    assert req.full_url == "https://api.example.test/api/v1/users/me"
    assert req.headers["Authorization"] == "Bearer test-key"
    assert result == load_fixture("whoami")


def test_default_base_url(http):
    set_json(http, load_fixture("whoami"))
    PostShiba("test-key").users.me()
    assert last_request(http).full_url == "https://app.postshiba.com/api/v1/users/me"


def test_emails_send(http):
    body = load_fixture("email_send_request")
    set_json(http, load_fixture("email_send_response"))
    result = client().emails.send(body)
    req = last_request(http)
    assert req.get_method() == "POST"
    assert req.full_url == "https://api.example.test/api/v1/emails"
    assert request_json(req) == body
    assert result == load_fixture("email_send_response")
    assert result["queued"] is True
    assert req.headers.get("X-Capsule-Cluster-Id") is None


def test_emails_send_template(http):
    body = load_fixture("email_send_template_request")
    set_json(http, load_fixture("email_send_template_response"))
    result = client().emails.send(body)
    req = last_request(http)
    assert req.get_method() == "POST"
    assert req.full_url == "https://api.example.test/api/v1/emails"
    assert request_json(req) == body
    assert result == load_fixture("email_send_template_response")
    assert req.headers.get("X-Capsule-Cluster-Id") is None


def test_emails_send_with_cluster_id(http):
    body = load_fixture("email_send_request")
    set_json(http, load_fixture("email_send_response"))
    result = client().emails.send(body, cluster_id="NmQpXr")
    req = last_request(http)
    assert req.get_method() == "POST"
    assert req.full_url == "https://api.example.test/api/v1/emails"
    assert req.headers["X-Capsule-Cluster-Id"] == "NmQpXr"
    assert request_json(req) == body
    assert result == load_fixture("email_send_response")


def test_send_on_cluster_idempotency_and_sandbox(http):
    body = load_fixture("email_send_request")
    set_json(http, load_fixture("email_sandbox_response"))
    result = client().emails.send_on_cluster("NmQpXr", body, idempotency_key="idem-1", sandbox=True)
    req = last_request(http)
    assert req.get_method() == "POST"
    assert req.full_url == "https://api.example.test/api/v1/teams/KjkAJW/clusters/NmQpXr/sends"
    assert req.headers["Idempotency-Key"] == "idem-1"
    payload = request_json(req)
    assert payload["sandbox"] is True
    assert payload["from"] == body["from"]
    assert "sandbox" not in body
    assert result == load_fixture("email_sandbox_response")
    assert result["queued"] is False


OPERATIONS = [
    ("users.me", lambda c: c.users.me(), "GET", "/api/v1/users/me", None, load_fixture("whoami")),
    (
        "emails.send",
        lambda c: c.emails.send(load_fixture("email_send_request")),
        "POST",
        "/api/v1/emails",
        load_fixture("email_send_request"),
        load_fixture("email_send_response"),
    ),
    (
        "emails.send_on_cluster",
        lambda c: c.emails.send_on_cluster("NmQpXr", load_fixture("email_send_request")),
        "POST",
        "/api/v1/teams/KjkAJW/clusters/NmQpXr/sends",
        load_fixture("email_send_request"),
        load_fixture("email_sandbox_response"),
    ),
    ("clusters.list", lambda c: c.clusters.list(), "GET", "/api/v1/teams/KjkAJW/clusters", None, [load_fixture("cluster")]),
    ("clusters.get", lambda c: c.clusters.get("NmQpXr"), "GET", "/api/v1/clusters/NmQpXr", None, load_fixture("cluster")),
    (
        "clusters.create",
        lambda c: c.clusters.create(load_fixture("cluster_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/clusters",
        load_fixture("cluster_create_request"),
        load_fixture("cluster"),
    ),
    (
        "clusters.update",
        lambda c: c.clusters.update("NmQpXr", load_fixture("cluster_update_request")),
        "PATCH",
        "/api/v1/clusters/NmQpXr",
        load_fixture("cluster_update_request"),
        load_fixture("cluster_updated"),
    ),
    ("clusters.suspend", lambda c: c.clusters.suspend("NmQpXr"), "POST", "/api/v1/clusters/NmQpXr/suspend", None, load_fixture("cluster_suspended")),
    ("clusters.resume", lambda c: c.clusters.resume("NmQpXr"), "POST", "/api/v1/clusters/NmQpXr/resume", None, load_fixture("cluster")),
    ("clusters.delete", lambda c: c.clusters.delete("NmQpXr"), "DELETE", "/api/v1/clusters/NmQpXr", None, load_fixture("cluster_deprovisioned")),
    (
        "clusters.boost",
        lambda c: c.clusters.boost("NmQpXr", load_fixture("cluster_boost_request")),
        "POST",
        "/api/v1/clusters/NmQpXr/boost",
        load_fixture("cluster_boost_request"),
        load_fixture("cluster_boosted"),
    ),
    (
        "clusters.extend_boost",
        lambda c: c.clusters.extend_boost("NmQpXr", load_fixture("cluster_extend_boost_request")),
        "POST",
        "/api/v1/clusters/NmQpXr/extend_boost",
        load_fixture("cluster_extend_boost_request"),
        load_fixture("cluster_boosted"),
    ),
    ("clusters.cancel_boost", lambda c: c.clusters.cancel_boost("NmQpXr"), "POST", "/api/v1/clusters/NmQpXr/cancel_boost", None, load_fixture("cluster")),
    ("network.list", lambda c: c.network.list(), "GET", "/api/v1/teams/KjkAJW/network", None, [load_fixture("network")]),
    (
        "network.create",
        lambda c: c.network.create(load_fixture("network_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/network",
        load_fixture("network_create_request"),
        load_fixture("network_assigned"),
    ),
    (
        "network.assign",
        lambda c: c.network.assign(load_fixture("network_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/network/assign",
        load_fixture("network_create_request"),
        load_fixture("network_dedicated"),
    ),
    (
        "network.unassign",
        lambda c: c.network.unassign(load_fixture("network_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/network/unassign",
        load_fixture("network_create_request"),
        load_fixture("network"),
    ),
    (
        "network.switch",
        lambda c: c.network.switch(load_fixture("network_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/network/switch",
        load_fixture("network_create_request"),
        load_fixture("network_assigned"),
    ),
    (
        "network.release",
        lambda c: c.network.release(load_fixture("network_release_request")),
        "POST",
        "/api/v1/teams/KjkAJW/network/release",
        load_fixture("network_release_request"),
        load_fixture("network_released"),
    ),
    (
        "sending_domains.list",
        lambda c: c.sending_domains.list(),
        "GET",
        "/api/v1/teams/KjkAJW/sending_domains",
        None,
        [load_fixture("sending_domain")],
    ),
    ("sending_domains.get", lambda c: c.sending_domains.get("HsVtYk"), "GET", "/api/v1/sending_domains/HsVtYk", None, load_fixture("sending_domain")),
    (
        "sending_domains.create",
        lambda c: c.sending_domains.create(load_fixture("sending_domain_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/sending_domains",
        load_fixture("sending_domain_create_request"),
        load_fixture("sending_domain"),
    ),
    (
        "sending_domains.update",
        lambda c: c.sending_domains.update("HsVtYk", load_fixture("sending_domain_update_request")),
        "PATCH",
        "/api/v1/sending_domains/HsVtYk",
        load_fixture("sending_domain_update_request"),
        load_fixture("sending_domain_updated"),
    ),
    ("sending_domains.refresh", lambda c: c.sending_domains.refresh("HsVtYk"), "POST", "/api/v1/sending_domains/HsVtYk/refresh", None, load_fixture("sending_domain")),
    ("sending_domains.verify", lambda c: c.sending_domains.verify("HsVtYk"), "POST", "/api/v1/sending_domains/HsVtYk/verify", None, load_fixture("sending_domain")),
    (
        "sending_domains.suspend",
        lambda c: c.sending_domains.suspend("HsVtYk"),
        "POST",
        "/api/v1/sending_domains/HsVtYk/suspend",
        None,
        load_fixture("sending_domain_suspended"),
    ),
    ("sending_domains.resume", lambda c: c.sending_domains.resume("HsVtYk"), "POST", "/api/v1/sending_domains/HsVtYk/resume", None, load_fixture("sending_domain")),
    (
        "sending_domains.make_primary",
        lambda c: c.sending_domains.make_primary("HsVtYk"),
        "POST",
        "/api/v1/sending_domains/HsVtYk/make_primary",
        None,
        load_fixture("sending_domain_primary"),
    ),
    ("sending_domains.delete", lambda c: c.sending_domains.delete("HsVtYk"), "DELETE", "/api/v1/sending_domains/HsVtYk", None, load_fixture("empty")),
    ("tenants.list", lambda c: c.tenants.list(), "GET", "/api/v1/teams/KjkAJW/tenants", None, [load_fixture("tenant")]),
    ("tenants.get", lambda c: c.tenants.get("WbLcFd"), "GET", "/api/v1/tenants/WbLcFd", None, load_fixture("tenant")),
    (
        "tenants.create",
        lambda c: c.tenants.create(load_fixture("tenant_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/tenants",
        load_fixture("tenant_create_request"),
        load_fixture("tenant"),
    ),
    ("tenants.delete", lambda c: c.tenants.delete("WbLcFd"), "DELETE", "/api/v1/tenants/WbLcFd", None, load_fixture("empty")),
    ("inboxes.list", lambda c: c.inboxes.list(), "GET", "/api/v1/teams/KjkAJW/inboxes", None, [load_fixture("inbox_index")]),
    ("inboxes.get", lambda c: c.inboxes.get("PqRzMn"), "GET", "/api/v1/inboxes/PqRzMn", None, load_fixture("inbox")),
    (
        "inboxes.create",
        lambda c: c.inboxes.create(load_fixture("inbox_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/inboxes",
        load_fixture("inbox_create_request"),
        load_fixture("inbox"),
    ),
    ("inboxes.verify", lambda c: c.inboxes.verify("PqRzMn"), "POST", "/api/v1/inboxes/PqRzMn/verify", None, load_fixture("inbox_index")),
    ("inboxes.delete", lambda c: c.inboxes.delete("PqRzMn"), "DELETE", "/api/v1/inboxes/PqRzMn", None, load_fixture("inbox_index")),
    ("messages.list", lambda c: c.messages.list("PqRzMn"), "GET", "/api/v1/inboxes/PqRzMn/inbound_messages", None, [load_fixture("message")]),
    ("messages.get", lambda c: c.messages.get("PqRzMn", "GxTyVu"), "GET", "/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu", None, load_fixture("message_show")),
    ("events.list_team", lambda c: c.events.list_team(), "GET", "/api/v1/teams/KjkAJW/message_events", None, [load_fixture("event")]),
    ("events.list", lambda c: c.events.list("NmQpXr"), "GET", "/api/v1/teams/KjkAJW/clusters/NmQpXr/message_events", None, [load_fixture("event")]),
    ("events.get", lambda c: c.events.get("JkLmNp"), "GET", "/api/v1/message_events/JkLmNp", None, load_fixture("event")),
    (
        "smtp_credentials.create",
        lambda c: c.smtp_credentials.create("NmQpXr", load_fixture("smtp_credential_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials",
        load_fixture("smtp_credential_create_request"),
        load_fixture("smtp_credential_create"),
    ),
    (
        "smtp_credentials.delete",
        lambda c: c.smtp_credentials.delete("NmQpXr", "RvWsXq"),
        "DELETE",
        "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq",
        None,
        load_fixture("smtp_credential_deleted"),
    ),
    ("webhooks.list", lambda c: c.webhooks.list(), "GET", "/api/v1/teams/KjkAJW/webhook_endpoints", None, [load_fixture("webhook")]),
    ("webhooks.get", lambda c: c.webhooks.get("CdFgHj"), "GET", "/api/v1/webhook_endpoints/CdFgHj", None, load_fixture("webhook_show")),
    (
        "webhooks.create",
        lambda c: c.webhooks.create(load_fixture("webhook_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/webhook_endpoints",
        load_fixture("webhook_create_request"),
        load_fixture("webhook_show"),
    ),
    (
        "webhooks.update",
        lambda c: c.webhooks.update("CdFgHj", load_fixture("webhook_update_request")),
        "PATCH",
        "/api/v1/webhook_endpoints/CdFgHj",
        load_fixture("webhook_update_request"),
        load_fixture("webhook"),
    ),
    ("webhooks.delete", lambda c: c.webhooks.delete("CdFgHj"), "DELETE", "/api/v1/webhook_endpoints/CdFgHj", None, load_fixture("empty")),
    ("templates.list", lambda c: c.templates.list(), "GET", "/api/v1/teams/KjkAJW/templates", None, [load_fixture("template")]),
    ("templates.get", lambda c: c.templates.get("TpLmQr"), "GET", "/api/v1/templates/TpLmQr", None, load_fixture("template")),
    (
        "templates.create",
        lambda c: c.templates.create(load_fixture("template_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/templates",
        load_fixture("template_create_request"),
        load_fixture("template"),
    ),
    (
        "templates.update",
        lambda c: c.templates.update("TpLmQr", load_fixture("template_update_request")),
        "PATCH",
        "/api/v1/templates/TpLmQr",
        load_fixture("template_update_request"),
        load_fixture("template_updated"),
    ),
    ("templates.publish", lambda c: c.templates.publish("TpLmQr"), "POST", "/api/v1/templates/TpLmQr/publish", None, load_fixture("template")),
    ("templates.duplicate", lambda c: c.templates.duplicate("TpLmQr"), "POST", "/api/v1/templates/TpLmQr/duplicate", None, load_fixture("template_duplicated")),
    ("templates.delete", lambda c: c.templates.delete("TpLmQr"), "DELETE", "/api/v1/templates/TpLmQr", None, load_fixture("empty")),
    ("suppressions.list", lambda c: c.suppressions.list(), "GET", "/api/v1/teams/KjkAJW/suppressions", None, [load_fixture("suppression")]),
    (
        "suppressions.create",
        lambda c: c.suppressions.create(load_fixture("suppression_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/suppressions",
        load_fixture("suppression_create_request"),
        load_fixture("suppression"),
    ),
    (
        "suppressions.import",
        lambda c: c.suppressions.import_(load_fixture("suppression_import_request")),
        "POST",
        "/api/v1/teams/KjkAJW/suppressions/import",
        load_fixture("suppression_import_request"),
        load_fixture("suppression_import"),
    ),
    ("suppressions.delete", lambda c: c.suppressions.delete("YtReWq"), "DELETE", "/api/v1/suppressions/YtReWq", None, load_fixture("empty")),
    ("firewall.get", lambda c: c.firewall.get(), "GET", "/api/v1/teams/KjkAJW/firewall", None, load_fixture("firewall")),
    (
        "firewall.update",
        lambda c: c.firewall.update(load_fixture("firewall_update_request")),
        "PATCH",
        "/api/v1/teams/KjkAJW/firewall",
        load_fixture("firewall_update_request"),
        load_fixture("firewall"),
    ),
    (
        "firewall.add_entry",
        lambda c: c.firewall.add_entry(load_fixture("firewall_entry_create_request")),
        "POST",
        "/api/v1/teams/KjkAJW/firewall_entries",
        load_fixture("firewall_entry_create_request"),
        load_fixture("firewall_entry"),
    ),
    ("firewall.delete_entry", lambda c: c.firewall.delete_entry("BnMkLo"), "DELETE", "/api/v1/firewall_entries/BnMkLo", None, load_fixture("empty")),
]


@pytest.mark.parametrize("name,call,method,path,request_body,response", OPERATIONS, ids=[row[0] for row in OPERATIONS])
def test_every_operation(http, name, call, method, path, request_body, response):
    set_json(http, response)
    result = call(client())
    req = last_request(http)
    assert req.get_method() == method
    assert req.full_url == "https://api.example.test" + path
    assert request_json(req) == request_body
    assert result == response


def test_download_attachment_path(http):
    set_bytes(http, b"png-bytes")
    result = client().messages.download_attachment("PqRzMn", "GxTyVu", 1)
    req = last_request(http)
    assert req.get_method() == "GET"
    assert req.full_url == "https://api.example.test/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu/attachments/1"
    assert result == b"png-bytes"


@pytest.mark.parametrize(
    "status,fixture",
    [
        (403, "error_403"),
        (422, "error_422"),
    ],
)
def test_error_raises(http, status, fixture):
    payload = load_fixture(fixture)
    set_json(http, payload, status=status)
    with pytest.raises(Error) as exc:
        client().emails.send(load_fixture("email_send_request"))
    assert exc.value.error == payload["error"]
    assert exc.value.field == payload["field"]
    assert exc.value.message == payload["message"]


def test_webhooks_verify_accept_and_reject():
    fixture = load_fixture("webhook_verify")
    client_ = PostShiba("test-key")
    assert client_.webhooks.verify(fixture["body"], fixture["signature"], fixture["timestamp"], fixture["secret"])
    assert not client_.webhooks.verify(fixture["body"], "sha256=00" * 32, fixture["timestamp"], fixture["secret"])
    assert not client_.webhooks.verify("[]", fixture["signature"], fixture["timestamp"], fixture["secret"])


def test_smtp_password_present_on_create_absent_on_delete(http):
    set_json(http, load_fixture("smtp_credential_create"))
    created = client().smtp_credentials.create("NmQpXr", load_fixture("smtp_credential_create_request"))
    assert created["password"] == "once-only-password"
    set_json(http, load_fixture("smtp_credential_deleted"))
    deleted = client().smtp_credentials.delete("NmQpXr", "RvWsXq")
    assert "password" not in deleted


def test_webhook_secret_omitted_on_list_and_update_present_on_get_and_create(http):
    set_json(http, [load_fixture("webhook")])
    listed = client().webhooks.list()
    assert "secret" not in listed[0]
    set_json(http, load_fixture("webhook_show"))
    shown = client().webhooks.get("CdFgHj")
    assert shown["secret"] == "hex-secret"
    set_json(http, load_fixture("webhook_show"))
    created = client().webhooks.create(load_fixture("webhook_create_request"))
    assert created["secret"] == "hex-secret"
    set_json(http, load_fixture("webhook"))
    updated = client().webhooks.update("CdFgHj", load_fixture("webhook_update_request"))
    assert updated == load_fixture("webhook")
    assert "secret" not in updated


def test_missing_team_id_raises(http):
    bare = PostShiba("test-key", base_url="https://api.example.test")
    with pytest.raises(Error) as exc:
        bare.clusters.list()
    assert exc.value.field == "team_id"
    assert http["requests"] == []


def test_import_without_django():
    import sys

    sys.modules.pop("postshiba.django", None)
    import postshiba

    assert hasattr(postshiba, "PostShiba")
    assert "postshiba.django" not in sys.modules


def _op(name, call, method, path, request_fixture, response_fixture):
    request_body = None if request_fixture is None else load_fixture(request_fixture)
    return (name, call, method, path, request_body, load_fixture(response_fixture))


CATALOG_OPERATIONS = [
    _op("emails.send_bulk", lambda c: c.emails.send_bulk(load_fixture("bulk_send_request")), "POST", "/api/v1/emails/bulk", "bulk_send_request", "bulk_send_accepted"),
    _op("emails.list_bulk", lambda c: c.emails.list_bulk(reference="invites-2026-11-28"), "GET", "/api/v1/emails/bulk?reference=invites-2026-11-28", None, "bulk_send_list"),
    _op("emails.get_bulk", lambda c: c.emails.get_bulk("bLkSnD"), "GET", "/api/v1/emails/bulk/bLkSnD", None, "bulk_send"),
    _op("clusters.reactivate", lambda c: c.clusters.reactivate("NmQpXr"), "POST", "/api/v1/clusters/NmQpXr/reactivate", None, "cluster_reactivated"),
    _op("clusters.set_auto_boost", lambda c: c.clusters.set_auto_boost("NmQpXr", load_fixture("cluster_auto_boost_request")), "PATCH", "/api/v1/clusters/NmQpXr/auto_boost", "cluster_auto_boost_request", "cluster_auto_boost"),
    _op("network.warmup", lambda c: c.network.warmup(load_fixture("network_warmup_request")), "POST", "/api/v1/teams/KjkAJW/network/warmup", "network_warmup_request", "network_warmup"),
    _op("ip_pools.list", lambda c: c.ip_pools.list(classification="bulk"), "GET", "/api/v1/teams/KjkAJW/ip_pools?classification=bulk", None, "ip_pool_list"),
    _op("ip_pools.get", lambda c: c.ip_pools.get("PoOlIp"), "GET", "/api/v1/ip_pools/PoOlIp", None, "ip_pool"),
    _op("ip_pools.create", lambda c: c.ip_pools.create(load_fixture("ip_pool_create_request")), "POST", "/api/v1/teams/KjkAJW/ip_pools", "ip_pool_create_request", "ip_pool_created"),
    _op("ip_pools.update", lambda c: c.ip_pools.update("PoOlIp", load_fixture("ip_pool_update_request")), "PATCH", "/api/v1/ip_pools/PoOlIp", "ip_pool_update_request", "ip_pool_updated"),
    _op("ip_pools.delete", lambda c: c.ip_pools.delete("PoOlIp"), "DELETE", "/api/v1/ip_pools/PoOlIp", None, "ip_pool_deleted"),
    _op("ip_pools.add_ip", lambda c: c.ip_pools.add_ip("PoOlIp", load_fixture("ip_pool_add_ip_request")), "POST", "/api/v1/ip_pools/PoOlIp/add_ip", "ip_pool_add_ip_request", "ip_pool_ip_added"),
    _op("ip_pools.remove_ip", lambda c: c.ip_pools.remove_ip("PoOlIp", load_fixture("ip_pool_remove_ip_request")), "POST", "/api/v1/ip_pools/PoOlIp/remove_ip", "ip_pool_remove_ip_request", "ip_pool_ip_removed"),
    _op("ip_pools.attach", lambda c: c.ip_pools.attach("PoOlIp", load_fixture("ip_pool_attach_request")), "POST", "/api/v1/ip_pools/PoOlIp/attach", "ip_pool_attach_request", "ip_pool_attached"),
    _op("ip_pools.detach", lambda c: c.ip_pools.detach("PoOlIp", load_fixture("ip_pool_attach_request")), "POST", "/api/v1/ip_pools/PoOlIp/detach", "ip_pool_attach_request", "ip_pool_detached"),
    _op("sending_domains.flush_queue", lambda c: c.sending_domains.flush_queue("HsVtYk"), "POST", "/api/v1/sending_domains/HsVtYk/flush_queue", None, "sending_domain_flushed"),
    _op("sending_domains.move", lambda c: c.sending_domains.move("HsVtYk", load_fixture("sending_domain_move_request")), "POST", "/api/v1/sending_domains/HsVtYk/move", "sending_domain_move_request", "sending_domain_moved"),
    _op("sending_domains.can_i_send_this", lambda c: c.sending_domains.can_i_send_this("HsVtYk"), "POST", "/api/v1/sending_domains/HsVtYk/can_i_send_this", None, "can_i_send_this_started"),
    _op("sending_domains.can_i_send_this_result", lambda c: c.sending_domains.can_i_send_this_result("HsVtYk", "tok_cist"), "GET", "/api/v1/sending_domains/HsVtYk/can_i_send_this?token=tok_cist", None, "can_i_send_this_ready"),
    _op("tenants.update", lambda c: c.tenants.update("WbLcFd", load_fixture("tenant_update_request")), "PATCH", "/api/v1/tenants/WbLcFd", "tenant_update_request", "tenant_updated"),
    _op("tenants.suspend", lambda c: c.tenants.suspend("WbLcFd"), "POST", "/api/v1/tenants/WbLcFd/suspend", None, "tenant_suspended"),
    _op("tenants.resume", lambda c: c.tenants.resume("WbLcFd"), "POST", "/api/v1/tenants/WbLcFd/resume", None, "tenant_resumed"),
    _op("inboxes.update", lambda c: c.inboxes.update("PqRzMn", load_fixture("inbox_update_request")), "PATCH", "/api/v1/inboxes/PqRzMn", "inbox_update_request", "inbox_updated"),
    _op("outbound_messages.list", lambda c: c.outbound_messages.list(q="receipt", before="OuTbMs", limit=25), "GET", "/api/v1/teams/KjkAJW/outbound_messages?q=receipt&before=OuTbMs&limit=25", None, "outbound_message_list"),
    _op("outbound_messages.get", lambda c: c.outbound_messages.get("OuTbMs"), "GET", "/api/v1/outbound_messages/OuTbMs", None, "outbound_message"),
    _op("outbound_retention.get", lambda c: c.outbound_retention.get(), "GET", "/api/v1/teams/KjkAJW/outbound_retention", None, "outbound_retention"),
    _op("outbound_retention.update", lambda c: c.outbound_retention.update(load_fixture("outbound_retention_update_request")), "PATCH", "/api/v1/teams/KjkAJW/outbound_retention", "outbound_retention_update_request", "outbound_retention_updated"),
    _op("dkim_signing.get", lambda c: c.dkim_signing.get(), "GET", "/api/v1/teams/KjkAJW/dkim_signing", None, "dkim_signing"),
    _op("dkim_signing.update", lambda c: c.dkim_signing.update(load_fixture("dkim_signing_update_request")), "PATCH", "/api/v1/teams/KjkAJW/dkim_signing", "dkim_signing_update_request", "dkim_signing_updated"),
    _op("recipients.get", lambda c: c.recipients.get("dest@example.com"), "GET", "/api/v1/teams/KjkAJW/recipients?email=dest%40example.com", None, "recipient"),
    _op(
        "analytics.get",
        lambda c: c.analytics.get(
            since="2026-09-15T12:00:00Z",
            until="2026-09-16T12:00:00Z",
            dimension="mx_provider",
            min_processed=5,
            compare=True,
            compare_since="2026-09-14T12:00:00Z",
            compare_until="2026-09-15T12:00:00Z",
        ),
        "GET",
        "/api/v1/teams/KjkAJW/analytics?since=2026-09-15T12%3A00%3A00Z&until=2026-09-16T12%3A00%3A00Z&dimension=mx_provider&min_processed=5&compare=true&compare_since=2026-09-14T12%3A00%3A00Z&compare_until=2026-09-15T12%3A00%3A00Z",
        None,
        "analytics",
    ),
    _op("status.get", lambda c: c.status.get(), "GET", "/api/v1/teams/KjkAJW/status", None, "status"),
    _op("planned_sends.list", lambda c: c.planned_sends.list(), "GET", "/api/v1/teams/KjkAJW/planned_sends", None, "planned_send_list"),
    _op("planned_sends.get", lambda c: c.planned_sends.get("PlAnSd"), "GET", "/api/v1/planned_sends/PlAnSd", None, "planned_send"),
    _op("planned_sends.create", lambda c: c.planned_sends.create(load_fixture("planned_send_create_request")), "POST", "/api/v1/teams/KjkAJW/planned_sends", "planned_send_create_request", "planned_send_created"),
    _op("planned_sends.cancel", lambda c: c.planned_sends.cancel("PlAnSd"), "DELETE", "/api/v1/planned_sends/PlAnSd", None, "planned_send_cancelled"),
    _op("support_tickets.list", lambda c: c.support_tickets.list(all=True), "GET", "/api/v1/teams/KjkAJW/support_tickets?all=true", None, "support_ticket_list"),
    _op("support_tickets.get", lambda c: c.support_tickets.get("SuPtKt"), "GET", "/api/v1/support_tickets/SuPtKt", None, "support_ticket"),
    _op("support_tickets.create", lambda c: c.support_tickets.create(load_fixture("support_ticket_create_request")), "POST", "/api/v1/teams/KjkAJW/support_tickets", "support_ticket_create_request", "support_ticket_created"),
    _op("support_tickets.reply", lambda c: c.support_tickets.reply("SuPtKt", load_fixture("support_ticket_reply_request")), "POST", "/api/v1/support_tickets/SuPtKt/reply", "support_ticket_reply_request", "support_ticket_replied"),
    _op("smtp_credentials.enable", lambda c: c.smtp_credentials.enable("NmQpXr", "RvWsXq"), "POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq/enable", None, "smtp_credential_enabled"),
    _op("webhooks.send_test", lambda c: c.webhooks.send_test("CdFgHj"), "POST", "/api/v1/webhook_endpoints/CdFgHj/send_test", None, "webhook_send_test"),
    _op("suppressions.bulk_delete", lambda c: c.suppressions.bulk_delete(load_fixture("suppression_bulk_delete_request")), "POST", "/api/v1/teams/KjkAJW/suppressions/bulk_delete", "suppression_bulk_delete_request", "suppression_bulk_delete"),
    _op("shield_sites.list", lambda c: c.shield_sites.list(), "GET", "/api/v1/teams/KjkAJW/shield_sites", None, "shield_site_list"),
    _op("shield_sites.get", lambda c: c.shield_sites.get("ShLdSt"), "GET", "/api/v1/shield_sites/ShLdSt", None, "shield_site"),
    _op("shield_sites.create", lambda c: c.shield_sites.create(load_fixture("shield_site_create_request")), "POST", "/api/v1/teams/KjkAJW/shield_sites", "shield_site_create_request", "shield_site_created"),
    _op("shield_sites.update", lambda c: c.shield_sites.update("ShLdSt", load_fixture("shield_site_update_request")), "PATCH", "/api/v1/shield_sites/ShLdSt", "shield_site_update_request", "shield_site_updated"),
    _op("shield_sites.rotate_secret", lambda c: c.shield_sites.rotate_secret("ShLdSt"), "POST", "/api/v1/shield_sites/ShLdSt/rotate_secret", None, "shield_site_rotated"),
    _op("shield_sites.delete", lambda c: c.shield_sites.delete("ShLdSt"), "DELETE", "/api/v1/shield_sites/ShLdSt", None, "empty"),
]


@pytest.mark.parametrize("name,call,method,path,request_body,response", CATALOG_OPERATIONS, ids=[row[0] for row in CATALOG_OPERATIONS])
def test_every_catalog_operation(http, name, call, method, path, request_body, response):
    set_json(http, response)
    result = call(client())
    req = last_request(http)
    assert req.get_method() == method
    assert req.full_url == "https://api.example.test" + path
    assert request_json(req) == request_body
    assert result == response


def test_outbound_messages_raw_returns_string(http):
    set_bytes(http, b"From: hello@mail.example.com\r\nSubject: Hi\r\n\r\nHi")
    result = client().outbound_messages.raw("OuTbMs")
    req = last_request(http)
    assert req.get_method() == "GET"
    assert req.full_url == "https://api.example.test/api/v1/outbound_messages/OuTbMs/raw"
    assert result == "From: hello@mail.example.com\r\nSubject: Hi\r\n\r\nHi"


def test_outbound_messages_download_attachment_path(http):
    set_bytes(http, b"png-bytes")
    result = client().outbound_messages.download_attachment("OuTbMs", 1)
    req = last_request(http)
    assert req.get_method() == "GET"
    assert req.full_url == "https://api.example.test/api/v1/outbound_messages/OuTbMs/attachments/1"
    assert result == b"png-bytes"


def test_send_bulk_with_cluster_id_and_no_idempotency_key(http):
    body = load_fixture("bulk_send_request")
    set_json(http, load_fixture("bulk_send_accepted"))
    result = client().emails.send_bulk(body, cluster_id="NmQpXr")
    req = last_request(http)
    assert req.full_url == "https://api.example.test/api/v1/emails/bulk"
    assert req.headers["X-Capsule-Cluster-Id"] == "NmQpXr"
    assert req.headers.get("Idempotency-Key") is None
    assert request_json(req) == body
    assert result == load_fixture("bulk_send_accepted")


def test_send_bulk_without_cluster_id_omits_header(http):
    set_json(http, load_fixture("bulk_send_accepted"))
    client().emails.send_bulk(load_fixture("bulk_send_request"))
    assert last_request(http).headers.get("X-Capsule-Cluster-Id") is None


def test_optional_query_params_are_omitted(http):
    set_json(http, load_fixture("bulk_send_list"))
    client().emails.list_bulk()
    assert last_request(http).full_url == "https://api.example.test/api/v1/emails/bulk"
    set_json(http, load_fixture("support_ticket_list"))
    client().support_tickets.list(all=False)
    assert last_request(http).full_url == "https://api.example.test/api/v1/teams/KjkAJW/support_tickets?all=false"
    set_json(http, load_fixture("analytics"))
    client().analytics.get(dimension="mx_provider")
    assert last_request(http).full_url == "https://api.example.test/api/v1/teams/KjkAJW/analytics?dimension=mx_provider"


def test_required_query_params_raise(http):
    with pytest.raises(Error) as exc:
        client().recipients.get(None)
    assert exc.value.field == "email"
    with pytest.raises(Error) as exc:
        client().sending_domains.can_i_send_this_result("HsVtYk", "")
    assert exc.value.field == "token"
    assert http["requests"] == []
