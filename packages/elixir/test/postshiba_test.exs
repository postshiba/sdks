defmodule PostShibaTest do
  use ExUnit.Case, async: true

  alias PostShiba.Catalog

  setup do
    bypass = Bypass.open()
    client = PostShiba.new("sk_test", "http://127.0.0.1:#{bypass.port}", "KjkAJW")
    {:ok, bypass: bypass, client: client}
  end

  test "sends Bearer auth and honors baseUrl", %{bypass: bypass} do
    Bypass.expect(bypass, "GET", "/api/v1/users/me", fn conn ->
      assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer sk_test"]
      json_resp(conn, Catalog.fixture("whoami"))
    end)

    client = PostShiba.new("sk_test", "http://127.0.0.1:#{bypass.port}/")
    assert PostShiba.Users.me(client) == Catalog.fixture("whoami")
  end

  test "sends an email", %{bypass: bypass, client: client} do
    body = Catalog.fixture("email_send_request")

    Bypass.expect(bypass, "POST", "/api/v1/emails", fn conn ->
      assert Plug.Conn.get_req_header(conn, "content-type")
             |> List.first()
             |> String.starts_with?("application/json")

      assert Plug.Conn.get_req_header(conn, "x-capsule-cluster-id") == []
      assert read_json(conn) == body
      json_resp(conn, Catalog.fixture("email_send_response"))
    end)

    assert PostShiba.Emails.send(client, body) == Catalog.fixture("email_send_response")
  end

  test "sends an email with a template", %{bypass: bypass, client: client} do
    body = Catalog.fixture("email_send_template_request")

    Bypass.expect(bypass, "POST", "/api/v1/emails", fn conn ->
      assert read_json(conn) == body
      json_resp(conn, Catalog.fixture("email_send_template_response"))
    end)

    assert PostShiba.Emails.send(client, body) == Catalog.fixture("email_send_template_response")
  end

  test "pins emails.send to a cluster", %{bypass: bypass, client: client} do
    body = Catalog.fixture("email_send_request")

    Bypass.expect(bypass, "POST", "/api/v1/emails", fn conn ->
      assert Plug.Conn.get_req_header(conn, "x-capsule-cluster-id") == ["NmQpXr"]
      json_resp(conn, Catalog.fixture("email_send_response"))
    end)

    assert PostShiba.Emails.send(client, body, cluster_id: "NmQpXr") ==
             Catalog.fixture("email_send_response")
  end

  test "sends on a cluster with Idempotency-Key and sandbox", %{bypass: bypass, client: client} do
    body = Catalog.fixture("email_send_request")

    Bypass.expect(bypass, "POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/sends", fn conn ->
      assert Plug.Conn.get_req_header(conn, "idempotency-key") == ["ikey-1"]
      assert read_json(conn) == Map.put(body, "sandbox", true)
      json_resp(conn, Catalog.fixture("email_sandbox_response"))
    end)

    result =
      PostShiba.Emails.send_on_cluster(client, "NmQpXr", body,
        idempotency_key: "ikey-1",
        sandbox: true
      )

    assert result == Catalog.fixture("email_sandbox_response")
  end

  test "covers every contract method", %{bypass: bypass, client: client} do
    Enum.each(contract_cases(), fn {name, call, method, path, request, response} ->
      Bypass.expect(bypass, method, path, fn conn ->
        if request do
          assert read_json(conn) == Catalog.fixture(request), name
        end

        json_resp(conn, response)
      end)

      assert call.(client) == response, name
    end)

    Bypass.expect(
      bypass,
      "GET",
      "/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu/attachments/1",
      fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/octet-stream")
        |> Plug.Conn.resp(200, "png")
      end
    )

    assert PostShiba.Messages.download_attachment(client, "PqRzMn", "GxTyVu", 1) == "png"
  end

  test "covers every catalog addition", %{bypass: bypass, client: client} do
    cases = catalog_cases()
    assert length(cases) == 49

    Enum.each(cases, fn {name, call, method, path, query, request, response} ->
      Bypass.expect(bypass, method, path, fn conn ->
        assert conn.query_string == (query || ""), name

        if request do
          assert read_json(conn) == Catalog.fixture(request), name
        else
          assert {:ok, "", _} = Plug.Conn.read_body(conn)
        end

        json_resp(conn, Catalog.fixture(response))
      end)

      assert call.(client) == Catalog.fixture(response), name
    end)
  end

  test "sends in bulk with a cluster id and no idempotency key", %{bypass: bypass, client: client} do
    body = Catalog.fixture("bulk_send_request")

    Bypass.expect(bypass, "POST", "/api/v1/emails/bulk", fn conn ->
      assert Plug.Conn.get_req_header(conn, "x-capsule-cluster-id") == ["NmQpXr"]
      assert Plug.Conn.get_req_header(conn, "idempotency-key") == []
      assert read_json(conn) == body
      json_resp(conn, Catalog.fixture("bulk_send_accepted"), 202)
    end)

    assert PostShiba.Emails.send_bulk(client, body, cluster_id: "NmQpXr") ==
             Catalog.fixture("bulk_send_accepted")
  end

  test "sends only the query parameters the caller sets", %{bypass: bypass, client: client} do
    Bypass.expect(bypass, "GET", "/api/v1/teams/KjkAJW/analytics", fn conn ->
      assert conn.query_string == ""
      json_resp(conn, Catalog.fixture("analytics"))
    end)

    assert PostShiba.Analytics.get(client) == Catalog.fixture("analytics")

    Bypass.expect(bypass, "GET", "/api/v1/emails/bulk", fn conn ->
      assert conn.query_string == ""
      json_resp(conn, Catalog.fixture("bulk_send_list"))
    end)

    assert PostShiba.Emails.list_bulk(client) == Catalog.fixture("bulk_send_list")
  end

  test "returns outbound raw source and attachment bytes", %{bypass: bypass, client: client} do
    raw = "From: hello@mail.example.com\r\nSubject: Hi\r\n\r\nhello\r\n"

    Bypass.expect(bypass, "GET", "/api/v1/outbound_messages/OuTbMs/raw", fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("message/rfc822")
      |> Plug.Conn.resp(200, raw)
    end)

    assert PostShiba.OutboundMessages.raw(client, "OuTbMs") == raw

    Bypass.expect(bypass, "GET", "/api/v1/outbound_messages/OuTbMs/attachments/1", fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/octet-stream")
      |> Plug.Conn.resp(200, "png")
    end)

    assert PostShiba.OutboundMessages.download_attachment(client, "OuTbMs", 1) == "png"
  end

  test "raises 403 and 422 from fixtures", %{bypass: bypass, client: client} do
    Bypass.expect(bypass, "POST", "/api/v1/teams/KjkAJW/clusters", fn conn ->
      json_resp(conn, Catalog.fixture("error_403"), 403)
    end)

    err_403 =
      assert_raise PostShiba.Error, fn ->
        PostShiba.Clusters.create(client, Catalog.fixture("cluster_create_request"))
      end

    assert err_403.error == Catalog.fixture("error_403")["error"]
    assert err_403.field == Catalog.fixture("error_403")["field"]
    assert err_403.message == Catalog.fixture("error_403")["message"]

    Bypass.expect(bypass, "POST", "/api/v1/emails", fn conn ->
      json_resp(conn, Catalog.fixture("error_422"), 422)
    end)

    err_422 =
      assert_raise PostShiba.Error, fn ->
        PostShiba.Emails.send(client, Catalog.fixture("email_send_request"))
      end

    assert err_422.error == Catalog.fixture("error_422")["error"]
    assert err_422.field == Catalog.fixture("error_422")["field"]
    assert err_422.message == Catalog.fixture("error_422")["message"]
  end

  test "verifies webhook signatures" do
    sample = Catalog.fixture("webhook_verify")

    assert PostShiba.Webhooks.verify(
             sample["body"],
             sample["timestamp"],
             sample["signature"],
             sample["secret"]
           )

    refute PostShiba.Webhooks.verify(
             sample["body"],
             sample["timestamp"],
             "sha256=00",
             sample["secret"]
           )
  end

  test "returns SMTP password on create and omits it on delete", %{bypass: bypass, client: client} do
    Bypass.expect(
      bypass,
      "POST",
      "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials",
      fn conn ->
        json_resp(conn, Catalog.fixture("smtp_credential_create"))
      end
    )

    created =
      PostShiba.SmtpCredentials.create(
        client,
        "NmQpXr",
        Catalog.fixture("smtp_credential_create_request")
      )

    assert created["password"] == "once-only-password"

    Bypass.expect(
      bypass,
      "DELETE",
      "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq",
      fn conn ->
        json_resp(conn, Catalog.fixture("smtp_credential_deleted"))
      end
    )

    deleted = PostShiba.SmtpCredentials.delete(client, "NmQpXr", "RvWsXq")
    refute Map.has_key?(deleted, "password")
  end

  test "omits webhook secret on list and update and returns it on get and create", %{
    bypass: bypass,
    client: client
  } do
    Bypass.expect(bypass, "GET", "/api/v1/teams/KjkAJW/webhook_endpoints", fn conn ->
      json_resp(conn, [Catalog.fixture("webhook")])
    end)

    [listed] = PostShiba.Webhooks.list(client)
    refute Map.has_key?(listed, "secret")

    Bypass.expect(bypass, "GET", "/api/v1/webhook_endpoints/CdFgHj", fn conn ->
      json_resp(conn, Catalog.fixture("webhook_show"))
    end)

    shown = PostShiba.Webhooks.get(client, "CdFgHj")
    assert shown["secret"] == "hex-secret"

    Bypass.expect(bypass, "POST", "/api/v1/teams/KjkAJW/webhook_endpoints", fn conn ->
      json_resp(conn, Catalog.fixture("webhook_show"))
    end)

    created = PostShiba.Webhooks.create(client, Catalog.fixture("webhook_create_request"))
    assert created["secret"] == "hex-secret"

    Bypass.expect(bypass, "PATCH", "/api/v1/webhook_endpoints/CdFgHj", fn conn ->
      json_resp(conn, Catalog.fixture("webhook"))
    end)

    updated =
      PostShiba.Webhooks.update(client, "CdFgHj", Catalog.fixture("webhook_update_request"))

    assert updated == Catalog.fixture("webhook")
    refute Map.has_key?(updated, "secret")
  end

  test "raises when team_id is missing on a team-scoped call" do
    client = PostShiba.new("sk_test")

    err =
      assert_raise PostShiba.Error, fn ->
        PostShiba.Clusters.list(client)
      end

    assert err.error == "missing_team_id"
    assert err.field == "team_id"
    assert err.message =~ "team_id"
  end

  defp contract_cases do
    [
      {"users.me", &PostShiba.Users.me/1, "GET", "/api/v1/users/me", nil,
       Catalog.fixture("whoami")},
      {"emails.send", &PostShiba.Emails.send(&1, Catalog.fixture("email_send_request")), "POST",
       "/api/v1/emails", "email_send_request", Catalog.fixture("email_send_response")},
      {"emails.sendOnCluster",
       &PostShiba.Emails.send_on_cluster(&1, "NmQpXr", Catalog.fixture("email_send_request")),
       "POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/sends", "email_send_request",
       Catalog.fixture("email_sandbox_response")},
      {"clusters.list", &PostShiba.Clusters.list/1, "GET", "/api/v1/teams/KjkAJW/clusters", nil,
       [Catalog.fixture("cluster")]},
      {"clusters.get", &PostShiba.Clusters.get(&1, "NmQpXr"), "GET", "/api/v1/clusters/NmQpXr",
       nil, Catalog.fixture("cluster")},
      {"clusters.create",
       &PostShiba.Clusters.create(&1, Catalog.fixture("cluster_create_request")), "POST",
       "/api/v1/teams/KjkAJW/clusters", "cluster_create_request", Catalog.fixture("cluster")},
      {"clusters.update",
       &PostShiba.Clusters.update(&1, "NmQpXr", Catalog.fixture("cluster_update_request")),
       "PATCH", "/api/v1/clusters/NmQpXr", "cluster_update_request",
       Catalog.fixture("cluster_updated")},
      {"clusters.suspend", &PostShiba.Clusters.suspend(&1, "NmQpXr"), "POST",
       "/api/v1/clusters/NmQpXr/suspend", nil, Catalog.fixture("cluster_suspended")},
      {"clusters.resume", &PostShiba.Clusters.resume(&1, "NmQpXr"), "POST",
       "/api/v1/clusters/NmQpXr/resume", nil, Catalog.fixture("cluster")},
      {"clusters.delete", &PostShiba.Clusters.delete(&1, "NmQpXr"), "DELETE",
       "/api/v1/clusters/NmQpXr", nil, Catalog.fixture("cluster_deprovisioned")},
      {"clusters.boost",
       &PostShiba.Clusters.boost(&1, "NmQpXr", Catalog.fixture("cluster_boost_request")), "POST",
       "/api/v1/clusters/NmQpXr/boost", "cluster_boost_request",
       Catalog.fixture("cluster_boosted")},
      {"clusters.extendBoost",
       &PostShiba.Clusters.extend_boost(
         &1,
         "NmQpXr",
         Catalog.fixture("cluster_extend_boost_request")
       ), "POST", "/api/v1/clusters/NmQpXr/extend_boost", "cluster_extend_boost_request",
       Catalog.fixture("cluster_boosted")},
      {"clusters.cancelBoost", &PostShiba.Clusters.cancel_boost(&1, "NmQpXr"), "POST",
       "/api/v1/clusters/NmQpXr/cancel_boost", nil, Catalog.fixture("cluster")},
      {"network.list", &PostShiba.Network.list/1, "GET", "/api/v1/teams/KjkAJW/network", nil,
       [Catalog.fixture("network")]},
      {"network.create", &PostShiba.Network.create(&1, Catalog.fixture("network_create_request")),
       "POST", "/api/v1/teams/KjkAJW/network", "network_create_request",
       Catalog.fixture("network_assigned")},
      {"network.assign", &PostShiba.Network.assign(&1, Catalog.fixture("network_create_request")),
       "POST", "/api/v1/teams/KjkAJW/network/assign", "network_create_request",
       Catalog.fixture("network_dedicated")},
      {"network.unassign",
       &PostShiba.Network.unassign(&1, Catalog.fixture("network_create_request")), "POST",
       "/api/v1/teams/KjkAJW/network/unassign", "network_create_request",
       Catalog.fixture("network")},
      {"network.switch", &PostShiba.Network.switch(&1, Catalog.fixture("network_create_request")),
       "POST", "/api/v1/teams/KjkAJW/network/switch", "network_create_request",
       Catalog.fixture("network_assigned")},
      {"network.release",
       &PostShiba.Network.release(&1, Catalog.fixture("network_release_request")), "POST",
       "/api/v1/teams/KjkAJW/network/release", "network_release_request",
       Catalog.fixture("network_released")},
      {"sendingDomains.list", &PostShiba.SendingDomains.list/1, "GET",
       "/api/v1/teams/KjkAJW/sending_domains", nil, [Catalog.fixture("sending_domain")]},
      {"sendingDomains.get", &PostShiba.SendingDomains.get(&1, "HsVtYk"), "GET",
       "/api/v1/sending_domains/HsVtYk", nil, Catalog.fixture("sending_domain")},
      {"sendingDomains.create",
       &PostShiba.SendingDomains.create(&1, Catalog.fixture("sending_domain_create_request")),
       "POST", "/api/v1/teams/KjkAJW/sending_domains", "sending_domain_create_request",
       Catalog.fixture("sending_domain")},
      {"sendingDomains.update",
       &PostShiba.SendingDomains.update(
         &1,
         "HsVtYk",
         Catalog.fixture("sending_domain_update_request")
       ), "PATCH", "/api/v1/sending_domains/HsVtYk", "sending_domain_update_request",
       Catalog.fixture("sending_domain_updated")},
      {"sendingDomains.refresh", &PostShiba.SendingDomains.refresh(&1, "HsVtYk"), "POST",
       "/api/v1/sending_domains/HsVtYk/refresh", nil, Catalog.fixture("sending_domain")},
      {"sendingDomains.verify", &PostShiba.SendingDomains.verify(&1, "HsVtYk"), "POST",
       "/api/v1/sending_domains/HsVtYk/verify", nil, Catalog.fixture("sending_domain")},
      {"sendingDomains.suspend", &PostShiba.SendingDomains.suspend(&1, "HsVtYk"), "POST",
       "/api/v1/sending_domains/HsVtYk/suspend", nil,
       Catalog.fixture("sending_domain_suspended")},
      {"sendingDomains.resume", &PostShiba.SendingDomains.resume(&1, "HsVtYk"), "POST",
       "/api/v1/sending_domains/HsVtYk/resume", nil, Catalog.fixture("sending_domain")},
      {"sendingDomains.makePrimary", &PostShiba.SendingDomains.make_primary(&1, "HsVtYk"), "POST",
       "/api/v1/sending_domains/HsVtYk/make_primary", nil,
       Catalog.fixture("sending_domain_primary")},
      {"sendingDomains.delete", &PostShiba.SendingDomains.delete(&1, "HsVtYk"), "DELETE",
       "/api/v1/sending_domains/HsVtYk", nil, Catalog.fixture("empty")},
      {"tenants.list", &PostShiba.Tenants.list/1, "GET", "/api/v1/teams/KjkAJW/tenants", nil,
       [Catalog.fixture("tenant")]},
      {"tenants.get", &PostShiba.Tenants.get(&1, "WbLcFd"), "GET", "/api/v1/tenants/WbLcFd", nil,
       Catalog.fixture("tenant")},
      {"tenants.create", &PostShiba.Tenants.create(&1, Catalog.fixture("tenant_create_request")),
       "POST", "/api/v1/teams/KjkAJW/tenants", "tenant_create_request",
       Catalog.fixture("tenant")},
      {"tenants.delete", &PostShiba.Tenants.delete(&1, "WbLcFd"), "DELETE",
       "/api/v1/tenants/WbLcFd", nil, Catalog.fixture("empty")},
      {"inboxes.list", &PostShiba.Inboxes.list/1, "GET", "/api/v1/teams/KjkAJW/inboxes", nil,
       [Catalog.fixture("inbox_index")]},
      {"inboxes.get", &PostShiba.Inboxes.get(&1, "PqRzMn"), "GET", "/api/v1/inboxes/PqRzMn", nil,
       Catalog.fixture("inbox")},
      {"inboxes.create", &PostShiba.Inboxes.create(&1, Catalog.fixture("inbox_create_request")),
       "POST", "/api/v1/teams/KjkAJW/inboxes", "inbox_create_request", Catalog.fixture("inbox")},
      {"inboxes.verify", &PostShiba.Inboxes.verify(&1, "PqRzMn"), "POST",
       "/api/v1/inboxes/PqRzMn/verify", nil, Catalog.fixture("inbox_index")},
      {"inboxes.delete", &PostShiba.Inboxes.delete(&1, "PqRzMn"), "DELETE",
       "/api/v1/inboxes/PqRzMn", nil, Catalog.fixture("inbox_index")},
      {"messages.list", &PostShiba.Messages.list(&1, "PqRzMn"), "GET",
       "/api/v1/inboxes/PqRzMn/inbound_messages", nil, [Catalog.fixture("message")]},
      {"messages.get", &PostShiba.Messages.get(&1, "PqRzMn", "GxTyVu"), "GET",
       "/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu", nil, Catalog.fixture("message_show")},
      {"events.listTeam", &PostShiba.Events.list_team/1, "GET",
       "/api/v1/teams/KjkAJW/message_events", nil, [Catalog.fixture("event")]},
      {"events.list", &PostShiba.Events.list(&1, "NmQpXr"), "GET",
       "/api/v1/teams/KjkAJW/clusters/NmQpXr/message_events", nil, [Catalog.fixture("event")]},
      {"events.get", &PostShiba.Events.get(&1, "JkLmNp"), "GET", "/api/v1/message_events/JkLmNp",
       nil, Catalog.fixture("event")},
      {"smtpCredentials.create",
       &PostShiba.SmtpCredentials.create(
         &1,
         "NmQpXr",
         Catalog.fixture("smtp_credential_create_request")
       ), "POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials",
       "smtp_credential_create_request", Catalog.fixture("smtp_credential_create")},
      {"smtpCredentials.delete", &PostShiba.SmtpCredentials.delete(&1, "NmQpXr", "RvWsXq"),
       "DELETE", "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq", nil,
       Catalog.fixture("smtp_credential_deleted")},
      {"webhooks.list", &PostShiba.Webhooks.list/1, "GET",
       "/api/v1/teams/KjkAJW/webhook_endpoints", nil, [Catalog.fixture("webhook")]},
      {"webhooks.get", &PostShiba.Webhooks.get(&1, "CdFgHj"), "GET",
       "/api/v1/webhook_endpoints/CdFgHj", nil, Catalog.fixture("webhook_show")},
      {"webhooks.create",
       &PostShiba.Webhooks.create(&1, Catalog.fixture("webhook_create_request")), "POST",
       "/api/v1/teams/KjkAJW/webhook_endpoints", "webhook_create_request",
       Catalog.fixture("webhook_show")},
      {"webhooks.update",
       &PostShiba.Webhooks.update(&1, "CdFgHj", Catalog.fixture("webhook_update_request")),
       "PATCH", "/api/v1/webhook_endpoints/CdFgHj", "webhook_update_request",
       Catalog.fixture("webhook")},
      {"webhooks.delete", &PostShiba.Webhooks.delete(&1, "CdFgHj"), "DELETE",
       "/api/v1/webhook_endpoints/CdFgHj", nil, Catalog.fixture("empty")},
      {"templates.list", &PostShiba.Templates.list/1, "GET", "/api/v1/teams/KjkAJW/templates",
       nil, [Catalog.fixture("template")]},
      {"templates.get", &PostShiba.Templates.get(&1, "TpLmQr"), "GET", "/api/v1/templates/TpLmQr",
       nil, Catalog.fixture("template")},
      {"templates.create",
       &PostShiba.Templates.create(&1, Catalog.fixture("template_create_request")), "POST",
       "/api/v1/teams/KjkAJW/templates", "template_create_request", Catalog.fixture("template")},
      {"templates.update",
       &PostShiba.Templates.update(&1, "TpLmQr", Catalog.fixture("template_update_request")),
       "PATCH", "/api/v1/templates/TpLmQr", "template_update_request",
       Catalog.fixture("template_updated")},
      {"templates.publish", &PostShiba.Templates.publish(&1, "TpLmQr"), "POST",
       "/api/v1/templates/TpLmQr/publish", nil, Catalog.fixture("template")},
      {"templates.duplicate", &PostShiba.Templates.duplicate(&1, "TpLmQr"), "POST",
       "/api/v1/templates/TpLmQr/duplicate", nil, Catalog.fixture("template_duplicated")},
      {"templates.delete", &PostShiba.Templates.delete(&1, "TpLmQr"), "DELETE",
       "/api/v1/templates/TpLmQr", nil, Catalog.fixture("empty")},
      {"suppressions.list", &PostShiba.Suppressions.list/1, "GET",
       "/api/v1/teams/KjkAJW/suppressions", nil, [Catalog.fixture("suppression")]},
      {"suppressions.create",
       &PostShiba.Suppressions.create(&1, Catalog.fixture("suppression_create_request")), "POST",
       "/api/v1/teams/KjkAJW/suppressions", "suppression_create_request",
       Catalog.fixture("suppression")},
      {"suppressions.import",
       &PostShiba.Suppressions.import(&1, Catalog.fixture("suppression_import_request")), "POST",
       "/api/v1/teams/KjkAJW/suppressions/import", "suppression_import_request",
       Catalog.fixture("suppression_import")},
      {"suppressions.delete", &PostShiba.Suppressions.delete(&1, "YtReWq"), "DELETE",
       "/api/v1/suppressions/YtReWq", nil, Catalog.fixture("empty")},
      {"firewall.get", &PostShiba.Firewall.get/1, "GET", "/api/v1/teams/KjkAJW/firewall", nil,
       Catalog.fixture("firewall")},
      {"firewall.update",
       &PostShiba.Firewall.update(&1, Catalog.fixture("firewall_update_request")), "PATCH",
       "/api/v1/teams/KjkAJW/firewall", "firewall_update_request", Catalog.fixture("firewall")},
      {"firewall.addEntry",
       &PostShiba.Firewall.add_entry(&1, Catalog.fixture("firewall_entry_create_request")),
       "POST", "/api/v1/teams/KjkAJW/firewall_entries", "firewall_entry_create_request",
       Catalog.fixture("firewall_entry")},
      {"firewall.deleteEntry", &PostShiba.Firewall.delete_entry(&1, "BnMkLo"), "DELETE",
       "/api/v1/firewall_entries/BnMkLo", nil, Catalog.fixture("empty")}
    ]
  end

  defp catalog_cases do
    [
      {"emails.sendBulk", &PostShiba.Emails.send_bulk(&1, Catalog.fixture("bulk_send_request")),
       "POST", "/api/v1/emails/bulk", nil, "bulk_send_request", "bulk_send_accepted"},
      {"emails.listBulk", &PostShiba.Emails.list_bulk(&1, reference: "invites-2026-11-28"), "GET",
       "/api/v1/emails/bulk", "reference=invites-2026-11-28", nil, "bulk_send_list"},
      {"emails.getBulk", &PostShiba.Emails.get_bulk(&1, "bLkSnD"), "GET",
       "/api/v1/emails/bulk/bLkSnD", nil, nil, "bulk_send"},
      {"clusters.reactivate", &PostShiba.Clusters.reactivate(&1, "NmQpXr"), "POST",
       "/api/v1/clusters/NmQpXr/reactivate", nil, nil, "cluster_reactivated"},
      {"clusters.setAutoBoost",
       &PostShiba.Clusters.set_auto_boost(
         &1,
         "NmQpXr",
         Catalog.fixture("cluster_auto_boost_request")
       ), "PATCH", "/api/v1/clusters/NmQpXr/auto_boost", nil, "cluster_auto_boost_request",
       "cluster_auto_boost"},
      {"network.warmup", &PostShiba.Network.warmup(&1, Catalog.fixture("network_warmup_request")),
       "POST", "/api/v1/teams/KjkAJW/network/warmup", nil, "network_warmup_request",
       "network_warmup"},
      {"ipPools.list", &PostShiba.IpPools.list(&1, classification: "bulk"), "GET",
       "/api/v1/teams/KjkAJW/ip_pools", "classification=bulk", nil, "ip_pool_list"},
      {"ipPools.get", &PostShiba.IpPools.get(&1, "PoOlIp"), "GET", "/api/v1/ip_pools/PoOlIp", nil,
       nil, "ip_pool"},
      {"ipPools.create", &PostShiba.IpPools.create(&1, Catalog.fixture("ip_pool_create_request")),
       "POST", "/api/v1/teams/KjkAJW/ip_pools", nil, "ip_pool_create_request", "ip_pool_created"},
      {"ipPools.update",
       &PostShiba.IpPools.update(&1, "PoOlIp", Catalog.fixture("ip_pool_update_request")),
       "PATCH", "/api/v1/ip_pools/PoOlIp", nil, "ip_pool_update_request", "ip_pool_updated"},
      {"ipPools.delete", &PostShiba.IpPools.delete(&1, "PoOlIp"), "DELETE",
       "/api/v1/ip_pools/PoOlIp", nil, nil, "ip_pool_deleted"},
      {"ipPools.addIp",
       &PostShiba.IpPools.add_ip(&1, "PoOlIp", Catalog.fixture("ip_pool_add_ip_request")), "POST",
       "/api/v1/ip_pools/PoOlIp/add_ip", nil, "ip_pool_add_ip_request", "ip_pool_ip_added"},
      {"ipPools.removeIp",
       &PostShiba.IpPools.remove_ip(&1, "PoOlIp", Catalog.fixture("ip_pool_remove_ip_request")),
       "POST", "/api/v1/ip_pools/PoOlIp/remove_ip", nil, "ip_pool_remove_ip_request",
       "ip_pool_ip_removed"},
      {"ipPools.attach",
       &PostShiba.IpPools.attach(&1, "PoOlIp", Catalog.fixture("ip_pool_attach_request")), "POST",
       "/api/v1/ip_pools/PoOlIp/attach", nil, "ip_pool_attach_request", "ip_pool_attached"},
      {"ipPools.detach",
       &PostShiba.IpPools.detach(&1, "PoOlIp", Catalog.fixture("ip_pool_attach_request")), "POST",
       "/api/v1/ip_pools/PoOlIp/detach", nil, "ip_pool_attach_request", "ip_pool_detached"},
      {"sendingDomains.flushQueue", &PostShiba.SendingDomains.flush_queue(&1, "HsVtYk"), "POST",
       "/api/v1/sending_domains/HsVtYk/flush_queue", nil, nil, "sending_domain_flushed"},
      {"sendingDomains.move",
       &PostShiba.SendingDomains.move(
         &1,
         "HsVtYk",
         Catalog.fixture("sending_domain_move_request")
       ), "POST", "/api/v1/sending_domains/HsVtYk/move", nil, "sending_domain_move_request",
       "sending_domain_moved"},
      {"sendingDomains.canISendThis", &PostShiba.SendingDomains.can_i_send_this(&1, "HsVtYk"),
       "POST", "/api/v1/sending_domains/HsVtYk/can_i_send_this", nil, nil,
       "can_i_send_this_started"},
      {"sendingDomains.canISendThisResult",
       &PostShiba.SendingDomains.can_i_send_this_result(&1, "HsVtYk", "tok_1"), "GET",
       "/api/v1/sending_domains/HsVtYk/can_i_send_this", "token=tok_1", nil,
       "can_i_send_this_ready"},
      {"tenants.update",
       &PostShiba.Tenants.update(&1, "WbLcFd", Catalog.fixture("tenant_update_request")), "PATCH",
       "/api/v1/tenants/WbLcFd", nil, "tenant_update_request", "tenant_updated"},
      {"tenants.suspend", &PostShiba.Tenants.suspend(&1, "WbLcFd"), "POST",
       "/api/v1/tenants/WbLcFd/suspend", nil, nil, "tenant_suspended"},
      {"tenants.resume", &PostShiba.Tenants.resume(&1, "WbLcFd"), "POST",
       "/api/v1/tenants/WbLcFd/resume", nil, nil, "tenant_resumed"},
      {"inboxes.update",
       &PostShiba.Inboxes.update(&1, "PqRzMn", Catalog.fixture("inbox_update_request")), "PATCH",
       "/api/v1/inboxes/PqRzMn", nil, "inbox_update_request", "inbox_updated"},
      {"outboundMessages.list",
       &PostShiba.OutboundMessages.list(&1, q: "ada@example.com", before: "OuTbMs", limit: 25),
       "GET", "/api/v1/teams/KjkAJW/outbound_messages",
       "q=ada%40example.com&before=OuTbMs&limit=25", nil, "outbound_message_list"},
      {"outboundMessages.get", &PostShiba.OutboundMessages.get(&1, "OuTbMs"), "GET",
       "/api/v1/outbound_messages/OuTbMs", nil, nil, "outbound_message"},
      {"outboundRetention.get", &PostShiba.OutboundRetention.get/1, "GET",
       "/api/v1/teams/KjkAJW/outbound_retention", nil, nil, "outbound_retention"},
      {"outboundRetention.update",
       &PostShiba.OutboundRetention.update(
         &1,
         Catalog.fixture("outbound_retention_update_request")
       ), "PATCH", "/api/v1/teams/KjkAJW/outbound_retention", nil,
       "outbound_retention_update_request", "outbound_retention_updated"},
      {"dkimSigning.get", &PostShiba.DkimSigning.get/1, "GET",
       "/api/v1/teams/KjkAJW/dkim_signing", nil, nil, "dkim_signing"},
      {"dkimSigning.update",
       &PostShiba.DkimSigning.update(&1, Catalog.fixture("dkim_signing_update_request")), "PATCH",
       "/api/v1/teams/KjkAJW/dkim_signing", nil, "dkim_signing_update_request",
       "dkim_signing_updated"},
      {"recipients.get", &PostShiba.Recipients.get(&1, "dest@example.com"), "GET",
       "/api/v1/teams/KjkAJW/recipients", "email=dest%40example.com", nil, "recipient"},
      {"analytics.get",
       &PostShiba.Analytics.get(&1,
         since: "2026-09-15T12:00:00Z",
         until: "2026-09-16T12:00:00Z",
         dimension: "mx_provider",
         min_processed: 5,
         compare: true,
         compare_since: "2026-09-14T12:00:00Z",
         compare_until: "2026-09-15T12:00:00Z"
       ), "GET", "/api/v1/teams/KjkAJW/analytics",
       "since=2026-09-15T12%3A00%3A00Z&until=2026-09-16T12%3A00%3A00Z&dimension=mx_provider" <>
         "&min_processed=5&compare=true&compare_since=2026-09-14T12%3A00%3A00Z" <>
         "&compare_until=2026-09-15T12%3A00%3A00Z", nil, "analytics"},
      {"status.get", &PostShiba.Status.get/1, "GET", "/api/v1/teams/KjkAJW/status", nil, nil,
       "status"},
      {"plannedSends.list", &PostShiba.PlannedSends.list/1, "GET",
       "/api/v1/teams/KjkAJW/planned_sends", nil, nil, "planned_send_list"},
      {"plannedSends.get", &PostShiba.PlannedSends.get(&1, "PlAnSd"), "GET",
       "/api/v1/planned_sends/PlAnSd", nil, nil, "planned_send"},
      {"plannedSends.create",
       &PostShiba.PlannedSends.create(&1, Catalog.fixture("planned_send_create_request")), "POST",
       "/api/v1/teams/KjkAJW/planned_sends", nil, "planned_send_create_request",
       "planned_send_created"},
      {"plannedSends.cancel", &PostShiba.PlannedSends.cancel(&1, "PlAnSd"), "DELETE",
       "/api/v1/planned_sends/PlAnSd", nil, nil, "planned_send_cancelled"},
      {"supportTickets.list", &PostShiba.SupportTickets.list(&1, all: true), "GET",
       "/api/v1/teams/KjkAJW/support_tickets", "all=true", nil, "support_ticket_list"},
      {"supportTickets.get", &PostShiba.SupportTickets.get(&1, "SuPtKt"), "GET",
       "/api/v1/support_tickets/SuPtKt", nil, nil, "support_ticket"},
      {"supportTickets.create",
       &PostShiba.SupportTickets.create(&1, Catalog.fixture("support_ticket_create_request")),
       "POST", "/api/v1/teams/KjkAJW/support_tickets", nil, "support_ticket_create_request",
       "support_ticket_created"},
      {"supportTickets.reply",
       &PostShiba.SupportTickets.reply(
         &1,
         "SuPtKt",
         Catalog.fixture("support_ticket_reply_request")
       ), "POST", "/api/v1/support_tickets/SuPtKt/reply", nil, "support_ticket_reply_request",
       "support_ticket_replied"},
      {"smtpCredentials.enable", &PostShiba.SmtpCredentials.enable(&1, "NmQpXr", "RvWsXq"),
       "POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq/enable", nil, nil,
       "smtp_credential_enabled"},
      {"webhooks.sendTest", &PostShiba.Webhooks.send_test(&1, "CdFgHj"), "POST",
       "/api/v1/webhook_endpoints/CdFgHj/send_test", nil, nil, "webhook_send_test"},
      {"suppressions.bulkDelete",
       &PostShiba.Suppressions.bulk_delete(
         &1,
         Catalog.fixture("suppression_bulk_delete_request")
       ), "POST", "/api/v1/teams/KjkAJW/suppressions/bulk_delete", nil,
       "suppression_bulk_delete_request", "suppression_bulk_delete"},
      {"shieldSites.list", &PostShiba.ShieldSites.list/1, "GET",
       "/api/v1/teams/KjkAJW/shield_sites", nil, nil, "shield_site_list"},
      {"shieldSites.get", &PostShiba.ShieldSites.get(&1, "ShLdSt"), "GET",
       "/api/v1/shield_sites/ShLdSt", nil, nil, "shield_site"},
      {"shieldSites.create",
       &PostShiba.ShieldSites.create(&1, Catalog.fixture("shield_site_create_request")), "POST",
       "/api/v1/teams/KjkAJW/shield_sites", nil, "shield_site_create_request",
       "shield_site_created"},
      {"shieldSites.update",
       &PostShiba.ShieldSites.update(&1, "ShLdSt", Catalog.fixture("shield_site_update_request")),
       "PATCH", "/api/v1/shield_sites/ShLdSt", nil, "shield_site_update_request",
       "shield_site_updated"},
      {"shieldSites.rotateSecret", &PostShiba.ShieldSites.rotate_secret(&1, "ShLdSt"), "POST",
       "/api/v1/shield_sites/ShLdSt/rotate_secret", nil, nil, "shield_site_rotated"},
      {"shieldSites.delete", &PostShiba.ShieldSites.delete(&1, "ShLdSt"), "DELETE",
       "/api/v1/shield_sites/ShLdSt", nil, nil, "empty"}
    ]
  end

  defp json_resp(conn, body, status \\ 200) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.resp(status, Jason.encode!(body))
  end

  defp read_json(conn) do
    {:ok, raw, _conn} = Plug.Conn.read_body(conn)
    Jason.decode!(raw)
  end
end
