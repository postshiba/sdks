# frozen_string_literal: true

require "test_helper"

class ClientTest < Minitest::Test
  include FixtureHelper

  TEAM = "KjkAJW"
  CLUSTER = "NmQpXr"
  SENDING_DOMAIN = "HsVtYk"
  TENANT = "WbLcFd"
  INBOX = "PqRzMn"
  MESSAGE = "GxTyVu"
  EVENT = "JkLmNp"
  SMTP = "RvWsXq"
  SUPPRESSION = "YtReWq"
  FIREWALL_ENTRY = "BnMkLo"
  WEBHOOK = "CdFgHj"
  TEMPLATE = "TpLmQr"
  IP_POOL = "PoOlIp"
  OUTBOUND_MESSAGE = "OuTbMs"
  PLANNED_SEND = "PlAnSd"
  SUPPORT_TICKET = "SuPtKt"
  SHIELD_SITE = "ShLdSt"
  BULK_SEND = "bLkSnD"

  def setup
    @client = PostShiba.new(api_key: "test-key", team_id: TEAM, base_url: "https://api.example.test")
  end

  def test_new_returns_client
    client = PostShiba.new(api_key: "k")
    assert_instance_of PostShiba::Client, client
    assert_equal "https://app.postshiba.com", client.base_url
  end

  def test_client_alias
    client = PostShiba::Client.new(api_key: "k", base_url: "https://custom.test")
    assert_equal "https://custom.test", client.base_url
  end

  def test_bearer_header_and_base_url_override
    stub_request(:get, "https://custom.test/api/v1/users/me")
      .with(headers: {"Authorization" => "Bearer abc"})
      .to_return(status: 200, body: fixture_json("whoami"), headers: {"Content-Type" => "application/json"})

    client = PostShiba.new(api_key: "abc", base_url: "https://custom.test")
    assert_equal fixture("whoami"), client.users_me
  end

  def test_send_email_happy_path
    stub_request(:post, "https://api.example.test/api/v1/emails")
      .with { |req|
        req.headers["Authorization"] == "Bearer test-key" &&
          req.headers["X-Capsule-Cluster-Id"].nil? &&
          JSON.parse(req.body) == fixture("email_send_request")
      }
      .to_return(status: 200, body: fixture_json("email_send_response"), headers: {"Content-Type" => "application/json"})

    assert_equal fixture("email_send_response"), @client.send_email(fixture("email_send_request"))
  end

  def test_send_email_published_template
    stub_request(:post, "https://api.example.test/api/v1/emails")
      .with { |req|
        req.headers["Authorization"] == "Bearer test-key" &&
          req.headers["X-Capsule-Cluster-Id"].nil? &&
          JSON.parse(req.body) == fixture("email_send_template_request")
      }
      .to_return(status: 200, body: fixture_json("email_send_template_response"), headers: {"Content-Type" => "application/json"})

    assert_equal fixture("email_send_template_response"), @client.send_email(fixture("email_send_template_request"))
  end

  def test_send_email_with_cluster_id
    stub_request(:post, "https://api.example.test/api/v1/emails")
      .with { |req|
        req.headers["Authorization"] == "Bearer test-key" &&
          req.headers["X-Capsule-Cluster-Id"] == "NmQpXr" &&
          JSON.parse(req.body) == fixture("email_send_request")
      }
      .to_return(status: 200, body: fixture_json("email_send_response"), headers: {"Content-Type" => "application/json"})

    result = @client.send_email(fixture("email_send_request"), cluster_id: CLUSTER)
    assert_equal fixture("email_send_response"), result
  end

  def test_send_on_cluster_idempotency_and_sandbox
    expected = fixture("email_send_request").merge("sandbox" => true)
    stub_request(:post, "https://api.example.test/api/v1/teams/#{TEAM}/clusters/#{CLUSTER}/sends")
      .with { |req|
        req.headers["Authorization"] == "Bearer test-key" &&
          req.headers["Idempotency-Key"] == "idem-1" &&
          JSON.parse(req.body) == expected
      }
      .to_return(status: 200, body: fixture_json("email_sandbox_response"), headers: {"Content-Type" => "application/json"})

    result = @client.send_on_cluster(CLUSTER, fixture("email_send_request"), idempotency_key: "idem-1", sandbox: true)
    assert_equal fixture("email_sandbox_response"), result
    assert_equal false, result["queued"]
  end

  def test_every_catalog_method
    catalog.each do |example|
      WebMock.reset!
      path = example[:path]
      http = example[:http]
      request_body = example[:request] ? fixture(example[:request]) : nil
      stub = stub_request(http, "https://api.example.test#{path}")
        .with { |req| matches_catalog_request?(req, request_body) }

      if example[:binary]
        stub.to_return(status: 200, body: "PNGDATA", headers: {"Content-Type" => "image/png"})
      elsif example[:raw]
        stub.to_return(status: 200, body: example[:raw], headers: {"Content-Type" => "message/rfc822"})
      else
        body = example[:list] ? JSON.generate([fixture(example[:response])]) : fixture_json(example[:response])
        stub.to_return(status: 200, body: body, headers: {"Content-Type" => "application/json"})
      end

      result = @client.public_send(example[:method], *example[:args], **example.fetch(:kwargs, {}))
      if example[:binary]
        assert_equal "PNGDATA", result, example[:method]
      elsif example[:raw]
        assert_equal example[:raw], result, example[:method]
      elsif example[:list]
        assert_equal [fixture(example[:response])], result, example[:method]
      else
        assert_equal fixture(example[:response]), result, example[:method]
      end
      assert_requested stub
    end
  end

  def test_send_bulk_email_with_cluster_id_and_no_idempotency_key
    stub_request(:post, "https://api.example.test/api/v1/emails/bulk")
      .with { |req|
        req.headers["Authorization"] == "Bearer test-key" &&
          req.headers["X-Capsule-Cluster-Id"] == CLUSTER &&
          req.headers["Idempotency-Key"].nil? &&
          JSON.parse(req.body) == fixture("bulk_send_request")
      }
      .to_return(status: 202, body: fixture_json("bulk_send_accepted"), headers: {"Content-Type" => "application/json"})

    assert_equal fixture("bulk_send_accepted"), @client.send_bulk_email(fixture("bulk_send_request"), cluster_id: CLUSTER)
  end

  def test_send_bulk_email_without_cluster_id_omits_header
    stub_request(:post, "https://api.example.test/api/v1/emails/bulk")
      .with { |req| req.headers["X-Capsule-Cluster-Id"].nil? }
      .to_return(status: 202, body: fixture_json("bulk_send_accepted"), headers: {"Content-Type" => "application/json"})

    assert_equal fixture("bulk_send_accepted"), @client.send_bulk_email(fixture("bulk_send_request"))
  end

  def test_unset_query_params_are_not_sent
    stub = stub_request(:get, "https://api.example.test/api/v1/emails/bulk")
      .with { |req| req.uri.query.nil? }
      .to_return(status: 200, body: fixture_json("bulk_send_list"), headers: {"Content-Type" => "application/json"})

    assert_equal fixture("bulk_send_list"), @client.list_bulk_sends
    assert_requested stub
  end

  def test_required_query_params_raise_when_missing
    assert_raises(ArgumentError) { @client.get_recipient(email: nil) }
    assert_raises(ArgumentError) { @client.can_i_send_this_result(SENDING_DOMAIN, token: "") }
  end

  def test_403_raises
    stub_request(:post, "https://api.example.test/api/v1/emails")
      .to_return(status: 403, body: fixture_json("error_403"), headers: {"Content-Type" => "application/json"})

    error = assert_raises(PostShiba::Error) { @client.send_email(fixture("email_send_request")) }
    assert_equal "cluster_not_ready", error.error
    assert_equal "cluster", error.field
    assert_equal "No sending-ready cluster on this team", error.message
  end

  def test_422_raises
    stub_request(:post, "https://api.example.test/api/v1/emails")
      .to_return(status: 422, body: fixture_json("error_422"), headers: {"Content-Type" => "application/json"})

    error = assert_raises(PostShiba::Error) { @client.send_email(fixture("email_send_request")) }
    assert_equal "invalid", error.error
    assert_equal "from", error.field
    assert_equal "From domain is not verified", error.message
  end

  def test_smtp_password_present_on_create_absent_on_delete
    stub_json(:post, "/api/v1/teams/#{TEAM}/clusters/#{CLUSTER}/smtp_credentials", "smtp_credential_create", request: fixture("smtp_credential_create_request"))
    created = @client.create_smtp_credential(CLUSTER, fixture("smtp_credential_create_request"))
    assert_equal "once-only-password", created["password"]

    stub_json(:delete, "/api/v1/teams/#{TEAM}/clusters/#{CLUSTER}/smtp_credentials/#{SMTP}", "smtp_credential_deleted")
    deleted = @client.delete_smtp_credential(CLUSTER, SMTP)
    refute deleted.key?("password")
  end

  def test_webhook_secret_omitted_on_list_and_update_present_on_get_and_create
    stub_request(:get, "https://api.example.test/api/v1/teams/#{TEAM}/webhook_endpoints")
      .to_return(status: 200, body: JSON.generate([fixture("webhook")]), headers: {"Content-Type" => "application/json"})
    listed = @client.list_webhooks
    refute listed.first.key?("secret")

    stub_json(:get, "/api/v1/webhook_endpoints/#{WEBHOOK}", "webhook_show")
    shown = @client.get_webhook(WEBHOOK)
    assert_equal "hex-secret", shown["secret"]

    stub_json(:post, "/api/v1/teams/#{TEAM}/webhook_endpoints", "webhook_show", request: fixture("webhook_create_request"))
    created = @client.create_webhook(fixture("webhook_create_request"))
    assert_equal "hex-secret", created["secret"]

    stub_json(:patch, "/api/v1/webhook_endpoints/#{WEBHOOK}", "webhook", request: fixture("webhook_update_request"))
    updated = @client.update_webhook(WEBHOOK, fixture("webhook_update_request"))
    assert_equal fixture("webhook"), updated
    refute updated.key?("secret")
  end

  def test_missing_team_id_raises_on_team_scoped_call
    client = PostShiba.new(api_key: "test-key")
    error = assert_raises(ArgumentError) { client.list_clusters }
    assert_match(/team_id/, error.message)
  end

  def test_users_me_does_not_require_team_id
    stub_request(:get, "https://app.postshiba.com/api/v1/users/me")
      .to_return(status: 200, body: fixture_json("whoami"), headers: {"Content-Type" => "application/json"})

    client = PostShiba.new(api_key: "test-key")
    assert_equal fixture("whoami"), client.users_me
  end

  def test_require_postshiba_without_action_mailer
    lib = File.expand_path("../lib", __dir__)
    script = <<~RUBY
      require "postshiba"
      abort "ActionMailer loaded" if defined?(ActionMailer)
      abort "missing client" unless defined?(PostShiba::Client)
      print "ok"
    RUBY
    output = IO.popen([{"RUBYOPT" => nil}, Gem.ruby, "-I", lib, "-e", script], &:read)
    assert_equal 0, $?.exitstatus, output
    assert_equal "ok", output
  end

  private

  def catalog
    [
      {method: :users_me, args: [], http: :get, path: "/api/v1/users/me", response: "whoami"},
      {method: :send_email, args: [fixture("email_send_request")], http: :post, path: "/api/v1/emails", request: "email_send_request", response: "email_send_response"},
      {method: :list_clusters, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/clusters", response: "cluster", list: true},
      {method: :get_cluster, args: [CLUSTER], http: :get, path: "/api/v1/clusters/#{CLUSTER}", response: "cluster"},
      {method: :create_cluster, args: [fixture("cluster_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/clusters", request: "cluster_create_request", response: "cluster"},
      {method: :update_cluster, args: [CLUSTER, fixture("cluster_update_request")], http: :patch, path: "/api/v1/clusters/#{CLUSTER}", request: "cluster_update_request", response: "cluster_updated"},
      {method: :suspend_cluster, args: [CLUSTER], http: :post, path: "/api/v1/clusters/#{CLUSTER}/suspend", response: "cluster_suspended"},
      {method: :resume_cluster, args: [CLUSTER], http: :post, path: "/api/v1/clusters/#{CLUSTER}/resume", response: "cluster"},
      {method: :delete_cluster, args: [CLUSTER], http: :delete, path: "/api/v1/clusters/#{CLUSTER}", response: "cluster_deprovisioned"},
      {method: :boost_cluster, args: [CLUSTER, fixture("cluster_boost_request")], http: :post, path: "/api/v1/clusters/#{CLUSTER}/boost", request: "cluster_boost_request", response: "cluster_boosted"},
      {method: :extend_cluster_boost, args: [CLUSTER, fixture("cluster_extend_boost_request")], http: :post, path: "/api/v1/clusters/#{CLUSTER}/extend_boost", request: "cluster_extend_boost_request", response: "cluster_boosted"},
      {method: :cancel_cluster_boost, args: [CLUSTER], http: :post, path: "/api/v1/clusters/#{CLUSTER}/cancel_boost", response: "cluster"},
      {method: :list_network, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/network", response: "network", list: true},
      {method: :create_network, args: [fixture("network_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/network", request: "network_create_request", response: "network_assigned"},
      {method: :assign_network, args: [fixture("network_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/network/assign", request: "network_create_request", response: "network_dedicated"},
      {method: :unassign_network, args: [fixture("network_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/network/unassign", request: "network_create_request", response: "network"},
      {method: :switch_network, args: [fixture("network_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/network/switch", request: "network_create_request", response: "network_assigned"},
      {method: :release_network, args: [fixture("network_release_request")], http: :post, path: "/api/v1/teams/#{TEAM}/network/release", request: "network_release_request", response: "network_released"},
      {method: :list_sending_domains, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/sending_domains", response: "sending_domain", list: true},
      {method: :get_sending_domain, args: [SENDING_DOMAIN], http: :get, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}", response: "sending_domain"},
      {method: :create_sending_domain, args: [fixture("sending_domain_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/sending_domains", request: "sending_domain_create_request", response: "sending_domain"},
      {method: :update_sending_domain, args: [SENDING_DOMAIN, fixture("sending_domain_update_request")], http: :patch, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}", request: "sending_domain_update_request", response: "sending_domain_updated"},
      {method: :refresh_sending_domain, args: [SENDING_DOMAIN], http: :post, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/refresh", response: "sending_domain"},
      {method: :verify_sending_domain, args: [SENDING_DOMAIN], http: :post, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/verify", response: "sending_domain"},
      {method: :suspend_sending_domain, args: [SENDING_DOMAIN], http: :post, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/suspend", response: "sending_domain_suspended"},
      {method: :resume_sending_domain, args: [SENDING_DOMAIN], http: :post, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/resume", response: "sending_domain"},
      {method: :make_sending_domain_primary, args: [SENDING_DOMAIN], http: :post, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/make_primary", response: "sending_domain_primary"},
      {method: :delete_sending_domain, args: [SENDING_DOMAIN], http: :delete, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}", response: "empty"},
      {method: :list_tenants, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/tenants", response: "tenant", list: true},
      {method: :get_tenant, args: [TENANT], http: :get, path: "/api/v1/tenants/#{TENANT}", response: "tenant"},
      {method: :create_tenant, args: [fixture("tenant_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/tenants", request: "tenant_create_request", response: "tenant"},
      {method: :delete_tenant, args: [TENANT], http: :delete, path: "/api/v1/tenants/#{TENANT}", response: "empty"},
      {method: :list_inboxes, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/inboxes", response: "inbox_index", list: true},
      {method: :get_inbox, args: [INBOX], http: :get, path: "/api/v1/inboxes/#{INBOX}", response: "inbox"},
      {method: :create_inbox, args: [fixture("inbox_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/inboxes", request: "inbox_create_request", response: "inbox"},
      {method: :verify_inbox, args: [INBOX], http: :post, path: "/api/v1/inboxes/#{INBOX}/verify", response: "inbox_index"},
      {method: :delete_inbox, args: [INBOX], http: :delete, path: "/api/v1/inboxes/#{INBOX}", response: "inbox_index"},
      {method: :list_messages, args: [INBOX], http: :get, path: "/api/v1/inboxes/#{INBOX}/inbound_messages", response: "message", list: true},
      {method: :get_message, args: [INBOX, MESSAGE], http: :get, path: "/api/v1/inboxes/#{INBOX}/inbound_messages/#{MESSAGE}", response: "message_show"},
      {method: :download_attachment, args: [INBOX, MESSAGE, 1], http: :get, path: "/api/v1/inboxes/#{INBOX}/inbound_messages/#{MESSAGE}/attachments/1", binary: true},
      {method: :list_team_events, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/message_events", response: "event", list: true},
      {method: :list_events, args: [CLUSTER], http: :get, path: "/api/v1/teams/#{TEAM}/clusters/#{CLUSTER}/message_events", response: "event", list: true},
      {method: :get_event, args: [EVENT], http: :get, path: "/api/v1/message_events/#{EVENT}", response: "event"},
      {method: :create_smtp_credential, args: [CLUSTER, fixture("smtp_credential_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/clusters/#{CLUSTER}/smtp_credentials", request: "smtp_credential_create_request", response: "smtp_credential_create"},
      {method: :delete_smtp_credential, args: [CLUSTER, SMTP], http: :delete, path: "/api/v1/teams/#{TEAM}/clusters/#{CLUSTER}/smtp_credentials/#{SMTP}", response: "smtp_credential_deleted"},
      {method: :list_webhooks, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/webhook_endpoints", response: "webhook", list: true},
      {method: :get_webhook, args: [WEBHOOK], http: :get, path: "/api/v1/webhook_endpoints/#{WEBHOOK}", response: "webhook_show"},
      {method: :create_webhook, args: [fixture("webhook_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/webhook_endpoints", request: "webhook_create_request", response: "webhook_show"},
      {method: :update_webhook, args: [WEBHOOK, fixture("webhook_update_request")], http: :patch, path: "/api/v1/webhook_endpoints/#{WEBHOOK}", request: "webhook_update_request", response: "webhook"},
      {method: :delete_webhook, args: [WEBHOOK], http: :delete, path: "/api/v1/webhook_endpoints/#{WEBHOOK}", response: "empty"},
      {method: :list_templates, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/templates", response: "template", list: true},
      {method: :get_template, args: [TEMPLATE], http: :get, path: "/api/v1/templates/#{TEMPLATE}", response: "template"},
      {method: :create_template, args: [fixture("template_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/templates", request: "template_create_request", response: "template"},
      {method: :update_template, args: [TEMPLATE, fixture("template_update_request")], http: :patch, path: "/api/v1/templates/#{TEMPLATE}", request: "template_update_request", response: "template_updated"},
      {method: :publish_template, args: [TEMPLATE], http: :post, path: "/api/v1/templates/#{TEMPLATE}/publish", response: "template"},
      {method: :duplicate_template, args: [TEMPLATE], http: :post, path: "/api/v1/templates/#{TEMPLATE}/duplicate", response: "template_duplicated"},
      {method: :delete_template, args: [TEMPLATE], http: :delete, path: "/api/v1/templates/#{TEMPLATE}", response: "empty"},
      {method: :list_suppressions, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/suppressions", response: "suppression", list: true},
      {method: :create_suppression, args: [fixture("suppression_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/suppressions", request: "suppression_create_request", response: "suppression"},
      {method: :import_suppressions, args: [fixture("suppression_import_request")], http: :post, path: "/api/v1/teams/#{TEAM}/suppressions/import", request: "suppression_import_request", response: "suppression_import"},
      {method: :delete_suppression, args: [SUPPRESSION], http: :delete, path: "/api/v1/suppressions/#{SUPPRESSION}", response: "empty"},
      {method: :get_firewall, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/firewall", response: "firewall"},
      {method: :update_firewall, args: [fixture("firewall_update_request")], http: :patch, path: "/api/v1/teams/#{TEAM}/firewall", request: "firewall_update_request", response: "firewall"},
      {method: :add_firewall_entry, args: [fixture("firewall_entry_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/firewall_entries", request: "firewall_entry_create_request", response: "firewall_entry"},
      {method: :delete_firewall_entry, args: [FIREWALL_ENTRY], http: :delete, path: "/api/v1/firewall_entries/#{FIREWALL_ENTRY}", response: "empty"},
      {method: :send_bulk_email, args: [fixture("bulk_send_request")], http: :post, path: "/api/v1/emails/bulk", request: "bulk_send_request", response: "bulk_send_accepted"},
      {method: :list_bulk_sends, args: [], kwargs: {reference: "invites-2026-11-28"}, http: :get, path: "/api/v1/emails/bulk?reference=invites-2026-11-28", response: "bulk_send_list"},
      {method: :get_bulk_send, args: [BULK_SEND], http: :get, path: "/api/v1/emails/bulk/#{BULK_SEND}", response: "bulk_send"},
      {method: :reactivate_cluster, args: [CLUSTER], http: :post, path: "/api/v1/clusters/#{CLUSTER}/reactivate", response: "cluster_reactivated"},
      {method: :set_cluster_auto_boost, args: [CLUSTER, fixture("cluster_auto_boost_request")], http: :patch, path: "/api/v1/clusters/#{CLUSTER}/auto_boost", request: "cluster_auto_boost_request", response: "cluster_auto_boost"},
      {method: :warmup_network, args: [fixture("network_warmup_request")], http: :post, path: "/api/v1/teams/#{TEAM}/network/warmup", request: "network_warmup_request", response: "network_warmup"},
      {method: :list_ip_pools, args: [], kwargs: {classification: "bulk"}, http: :get, path: "/api/v1/teams/#{TEAM}/ip_pools?classification=bulk", response: "ip_pool_list"},
      {method: :get_ip_pool, args: [IP_POOL], http: :get, path: "/api/v1/ip_pools/#{IP_POOL}", response: "ip_pool"},
      {method: :create_ip_pool, args: [fixture("ip_pool_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/ip_pools", request: "ip_pool_create_request", response: "ip_pool_created"},
      {method: :update_ip_pool, args: [IP_POOL, fixture("ip_pool_update_request")], http: :patch, path: "/api/v1/ip_pools/#{IP_POOL}", request: "ip_pool_update_request", response: "ip_pool_updated"},
      {method: :delete_ip_pool, args: [IP_POOL], http: :delete, path: "/api/v1/ip_pools/#{IP_POOL}", response: "ip_pool_deleted"},
      {method: :add_ip_pool_ip, args: [IP_POOL, fixture("ip_pool_add_ip_request")], http: :post, path: "/api/v1/ip_pools/#{IP_POOL}/add_ip", request: "ip_pool_add_ip_request", response: "ip_pool_ip_added"},
      {method: :remove_ip_pool_ip, args: [IP_POOL, fixture("ip_pool_remove_ip_request")], http: :post, path: "/api/v1/ip_pools/#{IP_POOL}/remove_ip", request: "ip_pool_remove_ip_request", response: "ip_pool_ip_removed"},
      {method: :attach_ip_pool, args: [IP_POOL, fixture("ip_pool_attach_request")], http: :post, path: "/api/v1/ip_pools/#{IP_POOL}/attach", request: "ip_pool_attach_request", response: "ip_pool_attached"},
      {method: :detach_ip_pool, args: [IP_POOL, fixture("ip_pool_attach_request")], http: :post, path: "/api/v1/ip_pools/#{IP_POOL}/detach", request: "ip_pool_attach_request", response: "ip_pool_detached"},
      {method: :flush_sending_domain_queue, args: [SENDING_DOMAIN], http: :post, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/flush_queue", response: "sending_domain_flushed"},
      {method: :move_sending_domain, args: [SENDING_DOMAIN, fixture("sending_domain_move_request")], http: :post, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/move", request: "sending_domain_move_request", response: "sending_domain_moved"},
      {method: :can_i_send_this, args: [SENDING_DOMAIN], http: :post, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/can_i_send_this", response: "can_i_send_this_started"},
      {method: :can_i_send_this_result, args: [SENDING_DOMAIN], kwargs: {token: "tok_cist"}, http: :get, path: "/api/v1/sending_domains/#{SENDING_DOMAIN}/can_i_send_this?token=tok_cist", response: "can_i_send_this_ready"},
      {method: :update_tenant, args: [TENANT, fixture("tenant_update_request")], http: :patch, path: "/api/v1/tenants/#{TENANT}", request: "tenant_update_request", response: "tenant_updated"},
      {method: :suspend_tenant, args: [TENANT], http: :post, path: "/api/v1/tenants/#{TENANT}/suspend", response: "tenant_suspended"},
      {method: :resume_tenant, args: [TENANT], http: :post, path: "/api/v1/tenants/#{TENANT}/resume", response: "tenant_resumed"},
      {method: :update_inbox, args: [INBOX, fixture("inbox_update_request")], http: :patch, path: "/api/v1/inboxes/#{INBOX}", request: "inbox_update_request", response: "inbox_updated"},
      {method: :list_outbound_messages, args: [], kwargs: {q: "ada@example.com", before: OUTBOUND_MESSAGE, limit: 50}, http: :get, path: "/api/v1/teams/#{TEAM}/outbound_messages?q=ada%40example.com&before=#{OUTBOUND_MESSAGE}&limit=50", response: "outbound_message_list"},
      {method: :get_outbound_message, args: [OUTBOUND_MESSAGE], http: :get, path: "/api/v1/outbound_messages/#{OUTBOUND_MESSAGE}", response: "outbound_message"},
      {method: :get_raw_outbound_message, args: [OUTBOUND_MESSAGE], http: :get, path: "/api/v1/outbound_messages/#{OUTBOUND_MESSAGE}/raw", raw: "From: hello@mail.example.com\r\nSubject: Hello\r\n\r\nHello\r\n"},
      {method: :download_outbound_attachment, args: [OUTBOUND_MESSAGE, 1], http: :get, path: "/api/v1/outbound_messages/#{OUTBOUND_MESSAGE}/attachments/1", binary: true},
      {method: :get_outbound_retention, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/outbound_retention", response: "outbound_retention"},
      {method: :update_outbound_retention, args: [fixture("outbound_retention_update_request")], http: :patch, path: "/api/v1/teams/#{TEAM}/outbound_retention", request: "outbound_retention_update_request", response: "outbound_retention_updated"},
      {method: :get_dkim_signing, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/dkim_signing", response: "dkim_signing"},
      {method: :update_dkim_signing, args: [fixture("dkim_signing_update_request")], http: :patch, path: "/api/v1/teams/#{TEAM}/dkim_signing", request: "dkim_signing_update_request", response: "dkim_signing_updated"},
      {method: :get_recipient, args: [], kwargs: {email: "dest@example.com"}, http: :get, path: "/api/v1/teams/#{TEAM}/recipients?email=dest%40example.com", response: "recipient"},
      {method: :get_analytics, args: [], kwargs: {since: "2026-09-15T12:00:00Z", until: "2026-09-16T12:00:00Z", dimension: "mx_provider", min_processed: 1, compare: false}, http: :get, path: "/api/v1/teams/#{TEAM}/analytics?since=2026-09-15T12%3A00%3A00Z&until=2026-09-16T12%3A00%3A00Z&dimension=mx_provider&min_processed=1&compare=false", response: "analytics"},
      {method: :get_status, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/status", response: "status"},
      {method: :list_planned_sends, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/planned_sends", response: "planned_send_list"},
      {method: :get_planned_send, args: [PLANNED_SEND], http: :get, path: "/api/v1/planned_sends/#{PLANNED_SEND}", response: "planned_send"},
      {method: :create_planned_send, args: [fixture("planned_send_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/planned_sends", request: "planned_send_create_request", response: "planned_send_created"},
      {method: :cancel_planned_send, args: [PLANNED_SEND], http: :delete, path: "/api/v1/planned_sends/#{PLANNED_SEND}", response: "planned_send_cancelled"},
      {method: :list_support_tickets, args: [], kwargs: {all: true}, http: :get, path: "/api/v1/teams/#{TEAM}/support_tickets?all=true", response: "support_ticket_list"},
      {method: :get_support_ticket, args: [SUPPORT_TICKET], http: :get, path: "/api/v1/support_tickets/#{SUPPORT_TICKET}", response: "support_ticket"},
      {method: :create_support_ticket, args: [fixture("support_ticket_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/support_tickets", request: "support_ticket_create_request", response: "support_ticket_created"},
      {method: :reply_to_support_ticket, args: [SUPPORT_TICKET, fixture("support_ticket_reply_request")], http: :post, path: "/api/v1/support_tickets/#{SUPPORT_TICKET}/reply", request: "support_ticket_reply_request", response: "support_ticket_replied"},
      {method: :enable_smtp_credential, args: [CLUSTER, SMTP], http: :post, path: "/api/v1/teams/#{TEAM}/clusters/#{CLUSTER}/smtp_credentials/#{SMTP}/enable", response: "smtp_credential_enabled"},
      {method: :send_test_webhook, args: [WEBHOOK], http: :post, path: "/api/v1/webhook_endpoints/#{WEBHOOK}/send_test", response: "webhook_send_test"},
      {method: :bulk_delete_suppressions, args: [fixture("suppression_bulk_delete_request")], http: :post, path: "/api/v1/teams/#{TEAM}/suppressions/bulk_delete", request: "suppression_bulk_delete_request", response: "suppression_bulk_delete"},
      {method: :list_shield_sites, args: [], http: :get, path: "/api/v1/teams/#{TEAM}/shield_sites", response: "shield_site_list"},
      {method: :get_shield_site, args: [SHIELD_SITE], http: :get, path: "/api/v1/shield_sites/#{SHIELD_SITE}", response: "shield_site"},
      {method: :create_shield_site, args: [fixture("shield_site_create_request")], http: :post, path: "/api/v1/teams/#{TEAM}/shield_sites", request: "shield_site_create_request", response: "shield_site_created"},
      {method: :update_shield_site, args: [SHIELD_SITE, fixture("shield_site_update_request")], http: :patch, path: "/api/v1/shield_sites/#{SHIELD_SITE}", request: "shield_site_update_request", response: "shield_site_updated"},
      {method: :rotate_shield_site_secret, args: [SHIELD_SITE], http: :post, path: "/api/v1/shield_sites/#{SHIELD_SITE}/rotate_secret", response: "shield_site_rotated"},
      {method: :delete_shield_site, args: [SHIELD_SITE], http: :delete, path: "/api/v1/shield_sites/#{SHIELD_SITE}", response: "empty"}
    ]
  end

  def stub_json(method, path, response_name, request: nil)
    stub_request(method, "https://api.example.test#{path}")
      .with { |req| matches_catalog_request?(req, request) }
      .to_return(status: 200, body: fixture_json(response_name), headers: {"Content-Type" => "application/json"})
  end

  def matches_catalog_request?(req, request_body)
    return false unless req.headers["Authorization"] == "Bearer test-key"
    return true if request_body.nil?

    JSON.parse(req.body) == request_body
  end
end
