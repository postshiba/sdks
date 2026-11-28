import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { PostShiba, PostShibaError } from "../src/index.js";

const catalog = join(dirname(fileURLToPath(import.meta.url)), "..", "../../fixtures/catalog");

function fixture(name: string) {
  return JSON.parse(readFileSync(join(catalog, `${name}.json`), "utf8"));
}

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}

describe("PostShiba", () => {
  const fetchMock = vi.fn();

  beforeEach(() => {
    fetchMock.mockReset();
    vi.stubGlobal("fetch", fetchMock);
  });

  afterEach(() => {
    vi.unstubAllGlobals();
  });

  function client(teamId: string | undefined = "KjkAJW") {
    return new PostShiba("sk_test", { teamId });
  }

  function lastCall() {
    expect(fetchMock).toHaveBeenCalled();
    const [url, init] = fetchMock.mock.calls.at(-1) as [string, RequestInit];
    return { url, init, headers: new Headers(init.headers) };
  }

  it("sends Bearer auth and honors baseUrl", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("whoami")));
    const custom = new PostShiba("sk_test", { baseUrl: "https://api.example.test/" });
    await custom.users.me();
    const { url, headers } = lastCall();
    expect(url).toBe("https://api.example.test/api/v1/users/me");
    expect(headers.get("Authorization")).toBe("Bearer sk_test");
  });

  it("sends an email", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("email_send_response")));
    const body = fixture("email_send_request");
    const result = await client().emails.send(body);
    const { url, init, headers } = lastCall();
    expect(url).toBe("https://app.postshiba.com/api/v1/emails");
    expect(init.method).toBe("POST");
    expect(headers.get("Content-Type")).toBe("application/json");
    expect(JSON.parse(String(init.body))).toEqual(body);
    expect(headers.get("X-Capsule-Cluster-Id")).toBeNull();
    expect(result).toEqual(fixture("email_send_response"));
  });

  it("sends a published template", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("email_send_template_response")));
    const body = fixture("email_send_template_request");
    const result = await client().emails.send(body);
    const { url, init, headers } = lastCall();
    expect(url).toBe("https://app.postshiba.com/api/v1/emails");
    expect(init.method).toBe("POST");
    expect(JSON.parse(String(init.body))).toEqual(body);
    expect(headers.get("X-Capsule-Cluster-Id")).toBeNull();
    expect(result).toEqual(fixture("email_send_template_response"));
  });

  it("sends an email with X-Capsule-Cluster-Id", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("email_send_response")));
    const body = fixture("email_send_request");
    const result = await client().emails.send(body, { clusterId: "NmQpXr" });
    const { url, init, headers } = lastCall();
    expect(url).toBe("https://app.postshiba.com/api/v1/emails");
    expect(init.method).toBe("POST");
    expect(headers.get("X-Capsule-Cluster-Id")).toBe("NmQpXr");
    expect(JSON.parse(String(init.body))).toEqual(body);
    expect(result).toEqual(fixture("email_send_response"));
  });

  it("sends on a cluster with Idempotency-Key and sandbox", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("email_sandbox_response")));
    const body = fixture("email_send_request");
    const result = await client().emails.sendOnCluster("NmQpXr", body, {
      idempotencyKey: "ikey-1",
      sandbox: true,
    });
    const { url, init, headers } = lastCall();
    expect(url).toBe("https://app.postshiba.com/api/v1/teams/KjkAJW/clusters/NmQpXr/sends");
    expect(headers.get("Idempotency-Key")).toBe("ikey-1");
    expect(JSON.parse(String(init.body))).toEqual({ ...body, sandbox: true });
    expect(result).toEqual(fixture("email_sandbox_response"));
  });

  it("covers every contract method", async () => {
    const cases: Array<{
      name: string;
      call: (c: PostShiba) => Promise<unknown>;
      method: string;
      path: string;
      request?: string;
      response: unknown;
    }> = [
      { name: "users.me", call: (c) => c.users.me(), method: "GET", path: "/api/v1/users/me", response: fixture("whoami") },
      {
        name: "emails.send",
        call: (c) => c.emails.send(fixture("email_send_request")),
        method: "POST",
        path: "/api/v1/emails",
        request: "email_send_request",
        response: fixture("email_send_response"),
      },
      {
        name: "emails.sendOnCluster",
        call: (c) => c.emails.sendOnCluster("NmQpXr", fixture("email_send_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/clusters/NmQpXr/sends",
        request: "email_send_request",
        response: fixture("email_sandbox_response"),
      },
      { name: "clusters.list", call: (c) => c.clusters.list(), method: "GET", path: "/api/v1/teams/KjkAJW/clusters", response: [fixture("cluster")] },
      { name: "clusters.get", call: (c) => c.clusters.get("NmQpXr"), method: "GET", path: "/api/v1/clusters/NmQpXr", response: fixture("cluster") },
      {
        name: "clusters.create",
        call: (c) => c.clusters.create(fixture("cluster_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/clusters",
        request: "cluster_create_request",
        response: fixture("cluster"),
      },
      {
        name: "clusters.update",
        call: (c) => c.clusters.update("NmQpXr", fixture("cluster_update_request")),
        method: "PATCH",
        path: "/api/v1/clusters/NmQpXr",
        request: "cluster_update_request",
        response: fixture("cluster_updated"),
      },
      { name: "clusters.suspend", call: (c) => c.clusters.suspend("NmQpXr"), method: "POST", path: "/api/v1/clusters/NmQpXr/suspend", response: fixture("cluster_suspended") },
      { name: "clusters.resume", call: (c) => c.clusters.resume("NmQpXr"), method: "POST", path: "/api/v1/clusters/NmQpXr/resume", response: fixture("cluster") },
      { name: "clusters.delete", call: (c) => c.clusters.delete("NmQpXr"), method: "DELETE", path: "/api/v1/clusters/NmQpXr", response: fixture("cluster_deprovisioned") },
      {
        name: "clusters.boost",
        call: (c) => c.clusters.boost("NmQpXr", fixture("cluster_boost_request")),
        method: "POST",
        path: "/api/v1/clusters/NmQpXr/boost",
        request: "cluster_boost_request",
        response: fixture("cluster_boosted"),
      },
      {
        name: "clusters.extendBoost",
        call: (c) => c.clusters.extendBoost("NmQpXr", fixture("cluster_extend_boost_request")),
        method: "POST",
        path: "/api/v1/clusters/NmQpXr/extend_boost",
        request: "cluster_extend_boost_request",
        response: fixture("cluster_boosted"),
      },
      { name: "clusters.cancelBoost", call: (c) => c.clusters.cancelBoost("NmQpXr"), method: "POST", path: "/api/v1/clusters/NmQpXr/cancel_boost", response: fixture("cluster") },
      { name: "network.list", call: (c) => c.network.list(), method: "GET", path: "/api/v1/teams/KjkAJW/network", response: [fixture("network")] },
      {
        name: "network.create",
        call: (c) => c.network.create(fixture("network_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/network",
        request: "network_create_request",
        response: fixture("network_assigned"),
      },
      {
        name: "network.assign",
        call: (c) => c.network.assign(fixture("network_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/network/assign",
        request: "network_create_request",
        response: fixture("network_dedicated"),
      },
      {
        name: "network.unassign",
        call: (c) => c.network.unassign(fixture("network_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/network/unassign",
        request: "network_create_request",
        response: fixture("network"),
      },
      {
        name: "network.switch",
        call: (c) => c.network.switch(fixture("network_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/network/switch",
        request: "network_create_request",
        response: fixture("network_assigned"),
      },
      {
        name: "network.release",
        call: (c) => c.network.release(fixture("network_release_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/network/release",
        request: "network_release_request",
        response: fixture("network_released"),
      },
      { name: "sendingDomains.list", call: (c) => c.sendingDomains.list(), method: "GET", path: "/api/v1/teams/KjkAJW/sending_domains", response: [fixture("sending_domain")] },
      { name: "sendingDomains.get", call: (c) => c.sendingDomains.get("HsVtYk"), method: "GET", path: "/api/v1/sending_domains/HsVtYk", response: fixture("sending_domain") },
      {
        name: "sendingDomains.create",
        call: (c) => c.sendingDomains.create(fixture("sending_domain_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/sending_domains",
        request: "sending_domain_create_request",
        response: fixture("sending_domain"),
      },
      {
        name: "sendingDomains.update",
        call: (c) => c.sendingDomains.update("HsVtYk", fixture("sending_domain_update_request")),
        method: "PATCH",
        path: "/api/v1/sending_domains/HsVtYk",
        request: "sending_domain_update_request",
        response: fixture("sending_domain_updated"),
      },
      { name: "sendingDomains.refresh", call: (c) => c.sendingDomains.refresh("HsVtYk"), method: "POST", path: "/api/v1/sending_domains/HsVtYk/refresh", response: fixture("sending_domain") },
      { name: "sendingDomains.verify", call: (c) => c.sendingDomains.verify("HsVtYk"), method: "POST", path: "/api/v1/sending_domains/HsVtYk/verify", response: fixture("sending_domain") },
      { name: "sendingDomains.suspend", call: (c) => c.sendingDomains.suspend("HsVtYk"), method: "POST", path: "/api/v1/sending_domains/HsVtYk/suspend", response: fixture("sending_domain_suspended") },
      { name: "sendingDomains.resume", call: (c) => c.sendingDomains.resume("HsVtYk"), method: "POST", path: "/api/v1/sending_domains/HsVtYk/resume", response: fixture("sending_domain") },
      { name: "sendingDomains.makePrimary", call: (c) => c.sendingDomains.makePrimary("HsVtYk"), method: "POST", path: "/api/v1/sending_domains/HsVtYk/make_primary", response: fixture("sending_domain_primary") },
      { name: "sendingDomains.delete", call: (c) => c.sendingDomains.delete("HsVtYk"), method: "DELETE", path: "/api/v1/sending_domains/HsVtYk", response: fixture("empty") },
      { name: "tenants.list", call: (c) => c.tenants.list(), method: "GET", path: "/api/v1/teams/KjkAJW/tenants", response: [fixture("tenant")] },
      { name: "tenants.get", call: (c) => c.tenants.get("WbLcFd"), method: "GET", path: "/api/v1/tenants/WbLcFd", response: fixture("tenant") },
      {
        name: "tenants.create",
        call: (c) => c.tenants.create(fixture("tenant_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/tenants",
        request: "tenant_create_request",
        response: fixture("tenant"),
      },
      { name: "tenants.delete", call: (c) => c.tenants.delete("WbLcFd"), method: "DELETE", path: "/api/v1/tenants/WbLcFd", response: fixture("empty") },
      { name: "inboxes.list", call: (c) => c.inboxes.list(), method: "GET", path: "/api/v1/teams/KjkAJW/inboxes", response: [fixture("inbox_index")] },
      { name: "inboxes.get", call: (c) => c.inboxes.get("PqRzMn"), method: "GET", path: "/api/v1/inboxes/PqRzMn", response: fixture("inbox") },
      {
        name: "inboxes.create",
        call: (c) => c.inboxes.create(fixture("inbox_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/inboxes",
        request: "inbox_create_request",
        response: fixture("inbox"),
      },
      { name: "inboxes.verify", call: (c) => c.inboxes.verify("PqRzMn"), method: "POST", path: "/api/v1/inboxes/PqRzMn/verify", response: fixture("inbox_index") },
      { name: "inboxes.delete", call: (c) => c.inboxes.delete("PqRzMn"), method: "DELETE", path: "/api/v1/inboxes/PqRzMn", response: fixture("inbox_index") },
      { name: "messages.list", call: (c) => c.messages.list("PqRzMn"), method: "GET", path: "/api/v1/inboxes/PqRzMn/inbound_messages", response: [fixture("message")] },
      { name: "messages.get", call: (c) => c.messages.get("PqRzMn", "GxTyVu"), method: "GET", path: "/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu", response: fixture("message_show") },
      { name: "events.listTeam", call: (c) => c.events.listTeam(), method: "GET", path: "/api/v1/teams/KjkAJW/message_events", response: [fixture("event")] },
      { name: "events.list", call: (c) => c.events.list("NmQpXr"), method: "GET", path: "/api/v1/teams/KjkAJW/clusters/NmQpXr/message_events", response: [fixture("event")] },
      { name: "events.get", call: (c) => c.events.get("JkLmNp"), method: "GET", path: "/api/v1/message_events/JkLmNp", response: fixture("event") },
      {
        name: "smtpCredentials.create",
        call: (c) => c.smtpCredentials.create("NmQpXr", fixture("smtp_credential_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials",
        request: "smtp_credential_create_request",
        response: fixture("smtp_credential_create"),
      },
      {
        name: "smtpCredentials.delete",
        call: (c) => c.smtpCredentials.delete("NmQpXr", "RvWsXq"),
        method: "DELETE",
        path: "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq",
        response: fixture("smtp_credential_deleted"),
      },
      { name: "webhooks.list", call: (c) => c.webhooks.list(), method: "GET", path: "/api/v1/teams/KjkAJW/webhook_endpoints", response: [fixture("webhook")] },
      { name: "webhooks.get", call: (c) => c.webhooks.get("CdFgHj"), method: "GET", path: "/api/v1/webhook_endpoints/CdFgHj", response: fixture("webhook_show") },
      {
        name: "webhooks.create",
        call: (c) => c.webhooks.create(fixture("webhook_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/webhook_endpoints",
        request: "webhook_create_request",
        response: fixture("webhook_show"),
      },
      {
        name: "webhooks.update",
        call: (c) => c.webhooks.update("CdFgHj", fixture("webhook_update_request")),
        method: "PATCH",
        path: "/api/v1/webhook_endpoints/CdFgHj",
        request: "webhook_update_request",
        response: fixture("webhook"),
      },
      { name: "webhooks.delete", call: (c) => c.webhooks.delete("CdFgHj"), method: "DELETE", path: "/api/v1/webhook_endpoints/CdFgHj", response: fixture("empty") },
      { name: "templates.list", call: (c) => c.templates.list(), method: "GET", path: "/api/v1/teams/KjkAJW/templates", response: [fixture("template")] },
      { name: "templates.get", call: (c) => c.templates.get("TpLmQr"), method: "GET", path: "/api/v1/templates/TpLmQr", response: fixture("template") },
      {
        name: "templates.create",
        call: (c) => c.templates.create(fixture("template_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/templates",
        request: "template_create_request",
        response: fixture("template"),
      },
      {
        name: "templates.update",
        call: (c) => c.templates.update("TpLmQr", fixture("template_update_request")),
        method: "PATCH",
        path: "/api/v1/templates/TpLmQr",
        request: "template_update_request",
        response: fixture("template_updated"),
      },
      { name: "templates.publish", call: (c) => c.templates.publish("TpLmQr"), method: "POST", path: "/api/v1/templates/TpLmQr/publish", response: fixture("template") },
      { name: "templates.duplicate", call: (c) => c.templates.duplicate("TpLmQr"), method: "POST", path: "/api/v1/templates/TpLmQr/duplicate", response: fixture("template_duplicated") },
      { name: "templates.delete", call: (c) => c.templates.delete("TpLmQr"), method: "DELETE", path: "/api/v1/templates/TpLmQr", response: fixture("empty") },
      { name: "suppressions.list", call: (c) => c.suppressions.list(), method: "GET", path: "/api/v1/teams/KjkAJW/suppressions", response: [fixture("suppression")] },
      {
        name: "suppressions.create",
        call: (c) => c.suppressions.create(fixture("suppression_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/suppressions",
        request: "suppression_create_request",
        response: fixture("suppression"),
      },
      {
        name: "suppressions.import",
        call: (c) => c.suppressions.import(fixture("suppression_import_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/suppressions/import",
        request: "suppression_import_request",
        response: fixture("suppression_import"),
      },
      { name: "suppressions.delete", call: (c) => c.suppressions.delete("YtReWq"), method: "DELETE", path: "/api/v1/suppressions/YtReWq", response: fixture("empty") },
      { name: "firewall.get", call: (c) => c.firewall.get(), method: "GET", path: "/api/v1/teams/KjkAJW/firewall", response: fixture("firewall") },
      {
        name: "firewall.update",
        call: (c) => c.firewall.update(fixture("firewall_update_request")),
        method: "PATCH",
        path: "/api/v1/teams/KjkAJW/firewall",
        request: "firewall_update_request",
        response: fixture("firewall"),
      },
      {
        name: "firewall.addEntry",
        call: (c) => c.firewall.addEntry(fixture("firewall_entry_create_request")),
        method: "POST",
        path: "/api/v1/teams/KjkAJW/firewall_entries",
        request: "firewall_entry_create_request",
        response: fixture("firewall_entry"),
      },
      { name: "firewall.deleteEntry", call: (c) => c.firewall.deleteEntry("BnMkLo"), method: "DELETE", path: "/api/v1/firewall_entries/BnMkLo", response: fixture("empty") },
    ];

    for (const row of cases) {
      fetchMock.mockResolvedValueOnce(jsonResponse(row.response));
      const result = await row.call(client());
      const { url, init } = lastCall();
      expect(url, row.name).toBe(`https://app.postshiba.com${row.path}`);
      expect(init.method, row.name).toBe(row.method);
      if (row.request) expect(JSON.parse(String(init.body)), row.name).toEqual(fixture(row.request));
      expect(result, row.name).toEqual(row.response);
    }

    fetchMock.mockResolvedValueOnce(new Response(Buffer.from("png"), { status: 200 }));
    const bytes = await client().messages.downloadAttachment("PqRzMn", "GxTyVu", 1);
    const { url, init } = lastCall();
    expect(url).toBe("https://app.postshiba.com/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu/attachments/1");
    expect(init.method).toBe("GET");
    expect(bytes).toBeInstanceOf(ArrayBuffer);
  });

  it("covers every catalog method added after firewall", async () => {
    type Row = {
      name: string;
      call: (c: PostShiba) => Promise<unknown>;
      method: string;
      path: string;
      request?: string;
      response: string;
    };
    const post = (name: string, call: Row["call"], path: string, response: string, request?: string): Row => ({
      name,
      call,
      method: "POST",
      path,
      response,
      request,
    });
    const get = (name: string, call: Row["call"], path: string, response: string): Row => ({ name, call, method: "GET", path, response });
    const patch = (name: string, call: Row["call"], path: string, request: string, response: string): Row => ({
      name,
      call,
      method: "PATCH",
      path,
      request,
      response,
    });
    const del = (name: string, call: Row["call"], path: string, response: string): Row => ({ name, call, method: "DELETE", path, response });
    const team = "/api/v1/teams/KjkAJW";

    const cases: Row[] = [
      post("emails.sendBulk", (c) => c.emails.sendBulk(fixture("bulk_send_request")), "/api/v1/emails/bulk", "bulk_send_accepted", "bulk_send_request"),
      get("emails.listBulk", (c) => c.emails.listBulk({ reference: "invites-2026-11-28" }), "/api/v1/emails/bulk?reference=invites-2026-11-28", "bulk_send_list"),
      get("emails.getBulk", (c) => c.emails.getBulk("bLkSnD"), "/api/v1/emails/bulk/bLkSnD", "bulk_send"),
      post("clusters.reactivate", (c) => c.clusters.reactivate("NmQpXr"), "/api/v1/clusters/NmQpXr/reactivate", "cluster_reactivated"),
      patch(
        "clusters.setAutoBoost",
        (c) => c.clusters.setAutoBoost("NmQpXr", fixture("cluster_auto_boost_request")),
        "/api/v1/clusters/NmQpXr/auto_boost",
        "cluster_auto_boost_request",
        "cluster_auto_boost",
      ),
      post("network.warmup", (c) => c.network.warmup(fixture("network_warmup_request")), `${team}/network/warmup`, "network_warmup", "network_warmup_request"),
      get("ipPools.list", (c) => c.ipPools.list({ classification: "bulk" }), `${team}/ip_pools?classification=bulk`, "ip_pool_list"),
      get("ipPools.get", (c) => c.ipPools.get("PoOlIp"), "/api/v1/ip_pools/PoOlIp", "ip_pool"),
      post("ipPools.create", (c) => c.ipPools.create(fixture("ip_pool_create_request")), `${team}/ip_pools`, "ip_pool_created", "ip_pool_create_request"),
      patch("ipPools.update", (c) => c.ipPools.update("PoOlIp", fixture("ip_pool_update_request")), "/api/v1/ip_pools/PoOlIp", "ip_pool_update_request", "ip_pool_updated"),
      del("ipPools.delete", (c) => c.ipPools.delete("PoOlIp"), "/api/v1/ip_pools/PoOlIp", "ip_pool_deleted"),
      post("ipPools.addIp", (c) => c.ipPools.addIp("PoOlIp", fixture("ip_pool_add_ip_request")), "/api/v1/ip_pools/PoOlIp/add_ip", "ip_pool_ip_added", "ip_pool_add_ip_request"),
      post(
        "ipPools.removeIp",
        (c) => c.ipPools.removeIp("PoOlIp", fixture("ip_pool_remove_ip_request")),
        "/api/v1/ip_pools/PoOlIp/remove_ip",
        "ip_pool_ip_removed",
        "ip_pool_remove_ip_request",
      ),
      post("ipPools.attach", (c) => c.ipPools.attach("PoOlIp", fixture("ip_pool_attach_request")), "/api/v1/ip_pools/PoOlIp/attach", "ip_pool_attached", "ip_pool_attach_request"),
      post("ipPools.detach", (c) => c.ipPools.detach("PoOlIp", fixture("ip_pool_attach_request")), "/api/v1/ip_pools/PoOlIp/detach", "ip_pool_detached", "ip_pool_attach_request"),
      post("sendingDomains.flushQueue", (c) => c.sendingDomains.flushQueue("HsVtYk"), "/api/v1/sending_domains/HsVtYk/flush_queue", "sending_domain_flushed"),
      post(
        "sendingDomains.move",
        (c) => c.sendingDomains.move("HsVtYk", fixture("sending_domain_move_request")),
        "/api/v1/sending_domains/HsVtYk/move",
        "sending_domain_moved",
        "sending_domain_move_request",
      ),
      post("sendingDomains.canISendThis", (c) => c.sendingDomains.canISendThis("HsVtYk"), "/api/v1/sending_domains/HsVtYk/can_i_send_this", "can_i_send_this_started"),
      get(
        "sendingDomains.canISendThisResult",
        (c) => c.sendingDomains.canISendThisResult("HsVtYk", "tok123"),
        "/api/v1/sending_domains/HsVtYk/can_i_send_this?token=tok123",
        "can_i_send_this_ready",
      ),
      patch("tenants.update", (c) => c.tenants.update("WbLcFd", fixture("tenant_update_request")), "/api/v1/tenants/WbLcFd", "tenant_update_request", "tenant_updated"),
      post("tenants.suspend", (c) => c.tenants.suspend("WbLcFd"), "/api/v1/tenants/WbLcFd/suspend", "tenant_suspended"),
      post("tenants.resume", (c) => c.tenants.resume("WbLcFd"), "/api/v1/tenants/WbLcFd/resume", "tenant_resumed"),
      patch("inboxes.update", (c) => c.inboxes.update("PqRzMn", fixture("inbox_update_request")), "/api/v1/inboxes/PqRzMn", "inbox_update_request", "inbox_updated"),
      get(
        "outboundMessages.list",
        (c) => c.outboundMessages.list({ q: "ada@example.com", before: "OuTbMs", limit: 50 }),
        `${team}/outbound_messages?q=ada%40example.com&before=OuTbMs&limit=50`,
        "outbound_message_list",
      ),
      get("outboundMessages.get", (c) => c.outboundMessages.get("OuTbMs"), "/api/v1/outbound_messages/OuTbMs", "outbound_message"),
      get("outboundRetention.get", (c) => c.outboundRetention.get(), `${team}/outbound_retention`, "outbound_retention"),
      patch(
        "outboundRetention.update",
        (c) => c.outboundRetention.update(fixture("outbound_retention_update_request")),
        `${team}/outbound_retention`,
        "outbound_retention_update_request",
        "outbound_retention_updated",
      ),
      get("dkimSigning.get", (c) => c.dkimSigning.get(), `${team}/dkim_signing`, "dkim_signing"),
      patch("dkimSigning.update", (c) => c.dkimSigning.update(fixture("dkim_signing_update_request")), `${team}/dkim_signing`, "dkim_signing_update_request", "dkim_signing_updated"),
      get("recipients.get", (c) => c.recipients.get("ada@example.com"), `${team}/recipients?email=ada%40example.com`, "recipient"),
      get(
        "analytics.get",
        (c) =>
          c.analytics.get({
            since: "2026-09-15T12:00:00Z",
            until: "2026-09-16T12:00:00Z",
            dimension: "mx_provider",
            minProcessed: 5,
            compare: true,
            compareSince: "2026-09-14T12:00:00Z",
            compareUntil: "2026-09-15T12:00:00Z",
          }),
        `${team}/analytics?since=2026-09-15T12%3A00%3A00Z&until=2026-09-16T12%3A00%3A00Z&dimension=mx_provider&min_processed=5&compare=true&compare_since=2026-09-14T12%3A00%3A00Z&compare_until=2026-09-15T12%3A00%3A00Z`,
        "analytics",
      ),
      get("status.get", (c) => c.status.get(), `${team}/status`, "status"),
      get("plannedSends.list", (c) => c.plannedSends.list(), `${team}/planned_sends`, "planned_send_list"),
      get("plannedSends.get", (c) => c.plannedSends.get("PlAnSd"), "/api/v1/planned_sends/PlAnSd", "planned_send"),
      post("plannedSends.create", (c) => c.plannedSends.create(fixture("planned_send_create_request")), `${team}/planned_sends`, "planned_send_created", "planned_send_create_request"),
      del("plannedSends.cancel", (c) => c.plannedSends.cancel("PlAnSd"), "/api/v1/planned_sends/PlAnSd", "planned_send_cancelled"),
      get("supportTickets.list", (c) => c.supportTickets.list({ all: true }), `${team}/support_tickets?all=true`, "support_ticket_list"),
      get("supportTickets.get", (c) => c.supportTickets.get("SuPtKt"), "/api/v1/support_tickets/SuPtKt", "support_ticket"),
      post(
        "supportTickets.create",
        (c) => c.supportTickets.create(fixture("support_ticket_create_request")),
        `${team}/support_tickets`,
        "support_ticket_created",
        "support_ticket_create_request",
      ),
      post(
        "supportTickets.reply",
        (c) => c.supportTickets.reply("SuPtKt", fixture("support_ticket_reply_request")),
        "/api/v1/support_tickets/SuPtKt/reply",
        "support_ticket_replied",
        "support_ticket_reply_request",
      ),
      post("smtpCredentials.enable", (c) => c.smtpCredentials.enable("NmQpXr", "RvWsXq"), `${team}/clusters/NmQpXr/smtp_credentials/RvWsXq/enable`, "smtp_credential_enabled"),
      post("webhooks.sendTest", (c) => c.webhooks.sendTest("CdFgHj"), "/api/v1/webhook_endpoints/CdFgHj/send_test", "webhook_send_test"),
      post(
        "suppressions.bulkDelete",
        (c) => c.suppressions.bulkDelete(fixture("suppression_bulk_delete_request")),
        `${team}/suppressions/bulk_delete`,
        "suppression_bulk_delete",
        "suppression_bulk_delete_request",
      ),
      get("shieldSites.list", (c) => c.shieldSites.list(), `${team}/shield_sites`, "shield_site_list"),
      get("shieldSites.get", (c) => c.shieldSites.get("ShLdSt"), "/api/v1/shield_sites/ShLdSt", "shield_site"),
      post("shieldSites.create", (c) => c.shieldSites.create(fixture("shield_site_create_request")), `${team}/shield_sites`, "shield_site_created", "shield_site_create_request"),
      patch("shieldSites.update", (c) => c.shieldSites.update("ShLdSt", fixture("shield_site_update_request")), "/api/v1/shield_sites/ShLdSt", "shield_site_update_request", "shield_site_updated"),
      post("shieldSites.rotateSecret", (c) => c.shieldSites.rotateSecret("ShLdSt"), "/api/v1/shield_sites/ShLdSt/rotate_secret", "shield_site_rotated"),
      del("shieldSites.delete", (c) => c.shieldSites.delete("ShLdSt"), "/api/v1/shield_sites/ShLdSt", "empty"),
    ];

    for (const row of cases) {
      const response = fixture(row.response);
      if (row.response.endsWith("_list")) expect(Array.isArray(response), row.name).toBe(true);
      fetchMock.mockResolvedValueOnce(jsonResponse(response));
      const result = await row.call(client());
      const { url, init } = lastCall();
      expect(url, row.name).toBe(`https://app.postshiba.com${row.path}`);
      expect(init.method, row.name).toBe(row.method);
      if (row.request) expect(JSON.parse(String(init.body)), row.name).toEqual(fixture(row.request));
      else expect(init.body, row.name).toBeUndefined();
      expect(result, row.name).toEqual(response);
    }

    // 49 JSON rows above plus outboundMessages.raw and outboundMessages.downloadAttachment below.
    expect(cases.length).toBe(49);

    const rfc822 = "From: hello@mail.example.com\r\nTo: ada@example.com\r\nSubject: Hi\r\n\r\nhello\r\n";
    fetchMock.mockResolvedValueOnce(new Response(rfc822, { status: 200, headers: { "content-type": "message/rfc822" } }));
    const raw = await client().outboundMessages.raw("OuTbMs");
    expect(lastCall().url).toBe("https://app.postshiba.com/api/v1/outbound_messages/OuTbMs/raw");
    expect(lastCall().init.method).toBe("GET");
    expect(raw).toBe(rfc822);

    fetchMock.mockResolvedValueOnce(new Response(Buffer.from("png"), { status: 200 }));
    const bytes = await client().outboundMessages.downloadAttachment("OuTbMs", 1);
    expect(lastCall().url).toBe("https://app.postshiba.com/api/v1/outbound_messages/OuTbMs/attachments/1");
    expect(lastCall().init.method).toBe("GET");
    expect(bytes).toBeInstanceOf(ArrayBuffer);
  });

  it("sends a bulk batch with X-Capsule-Cluster-Id and no Idempotency-Key", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("bulk_send_accepted")));
    const body = fixture("bulk_send_request");
    const result = await client().emails.sendBulk(body, { clusterId: "NmQpXr" });
    const { url, init, headers } = lastCall();
    expect(url).toBe("https://app.postshiba.com/api/v1/emails/bulk");
    expect(init.method).toBe("POST");
    expect(headers.get("X-Capsule-Cluster-Id")).toBe("NmQpXr");
    expect(headers.get("Idempotency-Key")).toBeNull();
    expect(JSON.parse(String(init.body))).toEqual(body);
    expect(result).toEqual(fixture("bulk_send_accepted"));

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("bulk_send_accepted")));
    await client().emails.sendBulk(body);
    expect(lastCall().headers.get("X-Capsule-Cluster-Id")).toBeNull();
  });

  it("sends only the query parameters the caller sets", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("bulk_send_list")));
    await client().emails.listBulk();
    expect(lastCall().url).toBe("https://app.postshiba.com/api/v1/emails/bulk");

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("outbound_message_list")));
    await client().outboundMessages.list({ limit: 10 });
    expect(lastCall().url).toBe("https://app.postshiba.com/api/v1/teams/KjkAJW/outbound_messages?limit=10");

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("support_ticket_list")));
    await client().supportTickets.list({ all: false });
    expect(lastCall().url).toBe("https://app.postshiba.com/api/v1/teams/KjkAJW/support_tickets?all=false");

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("analytics")));
    await client().analytics.get();
    expect(lastCall().url).toBe("https://app.postshiba.com/api/v1/teams/KjkAJW/analytics");
  });

  it("requires email for recipients.get and token for canISendThisResult", async () => {
    await expect(client().recipients.get("")).rejects.toThrow(/email/);
    await expect(client().sendingDomains.canISendThisResult("HsVtYk", "")).rejects.toThrow(/token/);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("raises 403 and 422 from fixtures", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("error_403"), 403));
    const forbidden = (await client().clusters.create(fixture("cluster_create_request")).catch((err) => err)) as PostShibaError;
    expect(forbidden).toBeInstanceOf(PostShibaError);
    expect(forbidden.error).toBe(fixture("error_403").error);
    expect(forbidden.field).toBe(fixture("error_403").field);
    expect(forbidden.message).toBe(fixture("error_403").message);

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("error_422"), 422));
    const invalid = (await client().emails.send(fixture("email_send_request")).catch((err) => err)) as PostShibaError;
    expect(invalid).toBeInstanceOf(PostShibaError);
    expect(invalid.error).toBe(fixture("error_422").error);
    expect(invalid.field).toBe(fixture("error_422").field);
    expect(invalid.message).toBe(fixture("error_422").message);
  });

  it("verifies webhook signatures", () => {
    const sample = fixture("webhook_verify");
    const ok = client().webhooks.verify(sample.body, sample.timestamp, sample.signature, sample.secret);
    expect(ok).toBe(true);
    const bad = client().webhooks.verify(sample.body, sample.timestamp, "sha256=00", sample.secret);
    expect(bad).toBe(false);
  });

  it("returns SMTP password on create and omits it on delete", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("smtp_credential_create")));
    const created = (await client().smtpCredentials.create("NmQpXr", fixture("smtp_credential_create_request"))) as Record<string, unknown>;
    expect(created.password).toBe("once-only-password");

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("smtp_credential_deleted")));
    const deleted = (await client().smtpCredentials.delete("NmQpXr", "RvWsXq")) as Record<string, unknown>;
    expect(deleted).not.toHaveProperty("password");
  });

  it("omits webhook secret on list and update and returns it on get and create", async () => {
    fetchMock.mockResolvedValueOnce(jsonResponse([fixture("webhook")]));
    const listed = (await client().webhooks.list()) as Array<Record<string, unknown>>;
    expect(listed[0]).not.toHaveProperty("secret");

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("webhook_show")));
    const shown = (await client().webhooks.get("CdFgHj")) as Record<string, unknown>;
    expect(shown.secret).toBe("hex-secret");

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("webhook_show")));
    const created = (await client().webhooks.create(fixture("webhook_create_request"))) as Record<string, unknown>;
    expect(created.secret).toBe("hex-secret");

    fetchMock.mockResolvedValueOnce(jsonResponse(fixture("webhook")));
    const updated = (await client().webhooks.update("CdFgHj", fixture("webhook_update_request"))) as Record<string, unknown>;
    expect(updated).toEqual(fixture("webhook"));
    expect(updated).not.toHaveProperty("secret");
  });

  it("raises when teamId is missing on a team-scoped call", async () => {
    await expect(new PostShiba("sk_test").clusters.list()).rejects.toThrow(/teamId/);
    expect(fetchMock).not.toHaveBeenCalled();
  });
});
