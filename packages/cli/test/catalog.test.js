import assert from "node:assert/strict";
import { mkdtemp, readFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, it } from "node:test";
import { commands, findCommand } from "../src/commands.js";
import { fakePrompts, fixture, jsonResponse, lastCall, mockFetch, runCli } from "../support.js";

const KEY = "sk_never_print_this_key";
const env = { POSTSHIBA_API_KEY: KEY, POSTSHIBA_TEAM_ID: "KjkAJW" };
const BASE = "https://app.postshiba.com";

// argv, method, path (with query), request fixture, response fixture.
const CASES = [
  [["emails", "send-bulk"], "POST", "/api/v1/emails/bulk", "bulk_send_request", "bulk_send_accepted"],
  [["emails", "list-bulk", "--reference", "invites-2026-11-28"], "GET", "/api/v1/emails/bulk?reference=invites-2026-11-28", null, "bulk_send_list"],
  [["emails", "get-bulk", "bLkSnD"], "GET", "/api/v1/emails/bulk/bLkSnD", null, "bulk_send"],
  [["clusters", "reactivate", "NmQpXr"], "POST", "/api/v1/clusters/NmQpXr/reactivate", null, "cluster_reactivated"],
  [["clusters", "set-auto-boost", "NmQpXr"], "PATCH", "/api/v1/clusters/NmQpXr/auto_boost", "cluster_auto_boost_request", "cluster_auto_boost"],
  [["network", "warmup"], "POST", "/api/v1/teams/KjkAJW/network/warmup", "network_warmup_request", "network_warmup"],
  [["ip-pools", "list", "--classification", "bulk"], "GET", "/api/v1/teams/KjkAJW/ip_pools?classification=bulk", null, "ip_pool_list"],
  [["ip-pools", "get", "PoOlIp"], "GET", "/api/v1/ip_pools/PoOlIp", null, "ip_pool"],
  [["ip-pools", "create"], "POST", "/api/v1/teams/KjkAJW/ip_pools", "ip_pool_create_request", "ip_pool_created"],
  [["ip-pools", "update", "PoOlIp"], "PATCH", "/api/v1/ip_pools/PoOlIp", "ip_pool_update_request", "ip_pool_updated"],
  [["ip-pools", "delete", "PoOlIp", "--yes"], "DELETE", "/api/v1/ip_pools/PoOlIp", null, "ip_pool_deleted"],
  [["ip-pools", "add-ip", "PoOlIp"], "POST", "/api/v1/ip_pools/PoOlIp/add_ip", "ip_pool_add_ip_request", "ip_pool_ip_added"],
  [["ip-pools", "remove-ip", "PoOlIp", "--yes"], "POST", "/api/v1/ip_pools/PoOlIp/remove_ip", "ip_pool_remove_ip_request", "ip_pool_ip_removed"],
  [["ip-pools", "attach", "PoOlIp"], "POST", "/api/v1/ip_pools/PoOlIp/attach", "ip_pool_attach_request", "ip_pool_attached"],
  [["ip-pools", "detach", "PoOlIp", "--yes"], "POST", "/api/v1/ip_pools/PoOlIp/detach", "ip_pool_attach_request", "ip_pool_detached"],
  [["sending-domains", "flush-queue", "HsVtYk", "--yes"], "POST", "/api/v1/sending_domains/HsVtYk/flush_queue", null, "sending_domain_flushed"],
  [["sending-domains", "move", "HsVtYk"], "POST", "/api/v1/sending_domains/HsVtYk/move", "sending_domain_move_request", "sending_domain_moved"],
  [["sending-domains", "can-i-send-this", "HsVtYk"], "POST", "/api/v1/sending_domains/HsVtYk/can_i_send_this", null, "can_i_send_this_started"],
  [["sending-domains", "can-i-send-this-result", "HsVtYk", "--token", "tok_cist"], "GET", "/api/v1/sending_domains/HsVtYk/can_i_send_this?token=tok_cist", null, "can_i_send_this_ready"],
  [["tenants", "update", "WbLcFd"], "PATCH", "/api/v1/tenants/WbLcFd", "tenant_update_request", "tenant_updated"],
  [["tenants", "suspend", "WbLcFd", "--yes"], "POST", "/api/v1/tenants/WbLcFd/suspend", null, "tenant_suspended"],
  [["tenants", "resume", "WbLcFd"], "POST", "/api/v1/tenants/WbLcFd/resume", null, "tenant_resumed"],
  [["inboxes", "update", "PqRzMn"], "PATCH", "/api/v1/inboxes/PqRzMn", "inbox_update_request", "inbox_updated"],
  [["outbound-messages", "list", "--q", "receipt", "--before", "OuTbMs", "--limit", "25"], "GET", "/api/v1/teams/KjkAJW/outbound_messages?q=receipt&before=OuTbMs&limit=25", null, "outbound_message_list"],
  [["outbound-messages", "get", "OuTbMs"], "GET", "/api/v1/outbound_messages/OuTbMs", null, "outbound_message"],
  [["outbound-retention", "get"], "GET", "/api/v1/teams/KjkAJW/outbound_retention", null, "outbound_retention"],
  [["outbound-retention", "update"], "PATCH", "/api/v1/teams/KjkAJW/outbound_retention", "outbound_retention_update_request", "outbound_retention_updated"],
  [["dkim-signing", "get"], "GET", "/api/v1/teams/KjkAJW/dkim_signing", null, "dkim_signing"],
  [["dkim-signing", "update"], "PATCH", "/api/v1/teams/KjkAJW/dkim_signing", "dkim_signing_update_request", "dkim_signing_updated"],
  [["recipients", "get", "--email", "ada+test@example.com"], "GET", "/api/v1/teams/KjkAJW/recipients?email=ada%2Btest%40example.com", null, "recipient"],
  [
    ["analytics", "get", "--since", "2026-11-01", "--until", "2026-11-28", "--dimension", "domain", "--min-processed", "10", "--compare", "--compare-since", "2026-10-01", "--compare-until", "2026-10-28"],
    "GET",
    "/api/v1/teams/KjkAJW/analytics?since=2026-11-01&until=2026-11-28&dimension=domain&min_processed=10&compare=true&compare_since=2026-10-01&compare_until=2026-10-28",
    null,
    "analytics",
  ],
  [["status", "get"], "GET", "/api/v1/teams/KjkAJW/status", null, "status"],
  [["planned-sends", "list"], "GET", "/api/v1/teams/KjkAJW/planned_sends", null, "planned_send_list"],
  [["planned-sends", "get", "PlAnSd"], "GET", "/api/v1/planned_sends/PlAnSd", null, "planned_send"],
  [["planned-sends", "create"], "POST", "/api/v1/teams/KjkAJW/planned_sends", "planned_send_create_request", "planned_send_created"],
  [["planned-sends", "cancel", "PlAnSd", "--yes"], "DELETE", "/api/v1/planned_sends/PlAnSd", null, "planned_send_cancelled"],
  [["support-tickets", "list", "--all"], "GET", "/api/v1/teams/KjkAJW/support_tickets?all=true", null, "support_ticket_list"],
  [["support-tickets", "get", "SuPtKt"], "GET", "/api/v1/support_tickets/SuPtKt", null, "support_ticket"],
  [["support-tickets", "create"], "POST", "/api/v1/teams/KjkAJW/support_tickets", "support_ticket_create_request", "support_ticket_created"],
  [["support-tickets", "reply", "SuPtKt"], "POST", "/api/v1/support_tickets/SuPtKt/reply", "support_ticket_reply_request", "support_ticket_replied"],
  [["smtp-credentials", "enable", "NmQpXr", "RvWsXq"], "POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq/enable", null, "smtp_credential_enabled"],
  [["webhooks", "send-test", "CdFgHj"], "POST", "/api/v1/webhook_endpoints/CdFgHj/send_test", null, "webhook_send_test"],
  [["suppressions", "bulk-delete", "--yes"], "POST", "/api/v1/teams/KjkAJW/suppressions/bulk_delete", "suppression_bulk_delete_request", "suppression_bulk_delete"],
  [["shield-sites", "list"], "GET", "/api/v1/teams/KjkAJW/shield_sites", null, "shield_site_list"],
  [["shield-sites", "get", "ShLdSt"], "GET", "/api/v1/shield_sites/ShLdSt", null, "shield_site"],
  [["shield-sites", "create"], "POST", "/api/v1/teams/KjkAJW/shield_sites", "shield_site_create_request", "shield_site_created"],
  [["shield-sites", "update", "ShLdSt"], "PATCH", "/api/v1/shield_sites/ShLdSt", "shield_site_update_request", "shield_site_updated"],
  [["shield-sites", "rotate-secret", "ShLdSt", "--yes"], "POST", "/api/v1/shield_sites/ShLdSt/rotate_secret", null, "shield_site_rotated"],
  [["shield-sites", "delete", "ShLdSt", "--yes"], "DELETE", "/api/v1/shield_sites/ShLdSt", null, {}],
];

describe("catalog commands", () => {
  for (const [argv, method, path, requestName, responseName] of CASES) {
    it(`${argv[0]} ${argv[1]} calls ${method} ${path}`, async () => {
      const response = typeof responseName === "string" ? fixture(responseName) : responseName;
      const fetchImpl = mockFetch(() => jsonResponse(response));
      const args = requestName ? [...argv, "--data", JSON.stringify(fixture(requestName))] : argv;
      const result = await runCli([...args, "--json"], { env, fetch: fetchImpl });
      assert.equal(result.code, 0, result.stderr);
      assert.equal(fetchImpl.calls.length, 1);
      const call = lastCall(fetchImpl);
      assert.equal(call.method, method);
      assert.equal(call.url, `${BASE}${path}`);
      assert.equal(call.headers.get("Authorization"), `Bearer ${KEY}`);
      if (requestName) assert.deepEqual(JSON.parse(call.body), fixture(requestName));
      else assert.equal(call.body, undefined);
      assert.deepEqual(JSON.parse(result.stdout), response);
      assert.doesNotMatch(`${result.stdout}${result.stderr}`, /sk_never_print_this_key/);
    });
  }

  it("emails send-bulk sends X-Capsule-Cluster-Id from --cluster and no Idempotency-Key", async () => {
    const fetchImpl = mockFetch(() => jsonResponse(fixture("bulk_send_accepted"), 202));
    const result = await runCli(
      ["emails", "send-bulk", "--cluster", "NmQpXr", "--data", JSON.stringify(fixture("bulk_send_request")), "--json"],
      { env, fetch: fetchImpl },
    );
    assert.equal(result.code, 0, result.stderr);
    const call = lastCall(fetchImpl);
    assert.equal(call.headers.get("X-Capsule-Cluster-Id"), "NmQpXr");
    assert.equal(call.headers.get("Idempotency-Key"), null);
  });

  it("emails send-bulk omits the cluster header when no cluster is set", async () => {
    const fetchImpl = mockFetch(() => jsonResponse(fixture("bulk_send_accepted"), 202));
    await runCli(["emails", "send-bulk", "--data", JSON.stringify(fixture("bulk_send_request")), "--json"], { env, fetch: fetchImpl });
    assert.equal(lastCall(fetchImpl).headers.get("X-Capsule-Cluster-Id"), null);
  });

  it("outbound-messages raw writes the message/rfc822 body as-is", async () => {
    const eml = "From: hello@mail.example.com\r\nSubject: Your receipt\r\n\r\nThanks\r\n";
    const fetchImpl = mockFetch(() => new Response(eml, { status: 200, headers: { "content-type": "message/rfc822" } }));
    const result = await runCli(["outbound-messages", "raw", "OuTbMs"], { env, fetch: fetchImpl });
    assert.equal(result.code, 0, result.stderr);
    assert.equal(lastCall(fetchImpl).url, `${BASE}/api/v1/outbound_messages/OuTbMs/raw`);
    assert.equal(result.stdout, eml);
  });

  it("outbound-messages download-attachment writes bytes to --output", async () => {
    const dir = await mkdtemp(join(tmpdir(), "postshiba-cli-"));
    const output = join(dir, "receipt.pdf");
    const fetchImpl = mockFetch(() => new Response(Buffer.from("pdf-bytes"), { status: 200 }));
    const result = await runCli(["outbound-messages", "download-attachment", "OuTbMs", "1", "--output", output], {
      env,
      fetch: fetchImpl,
    });
    assert.equal(result.code, 0, result.stderr);
    assert.equal(lastCall(fetchImpl).url, `${BASE}/api/v1/outbound_messages/OuTbMs/attachments/1`);
    assert.equal(await readFile(output, "utf8"), "pdf-bytes");
  });
});

describe("query flags", () => {
  it("sends no query string when no flag is set", async () => {
    const fetchImpl = mockFetch(() => jsonResponse(fixture("outbound_message_list")));
    const result = await runCli(["outbound-messages", "list", "--json"], { env, fetch: fetchImpl });
    assert.equal(result.code, 0);
    assert.equal(lastCall(fetchImpl).url, `${BASE}/api/v1/teams/KjkAJW/outbound_messages`);
  });

  it("sends only the flags the caller set", async () => {
    const fetchImpl = mockFetch(() => jsonResponse(fixture("outbound_message_list")));
    await runCli(["outbound-messages", "list", "--limit", "5", "--json"], { env, fetch: fetchImpl });
    assert.equal(lastCall(fetchImpl).url, `${BASE}/api/v1/teams/KjkAJW/outbound_messages?limit=5`);
  });

  for (const [argv, flag] of [
    [["recipients", "get"], "--email"],
    [["sending-domains", "can-i-send-this-result", "HsVtYk"], "--token"],
  ]) {
    it(`exits 2 when ${argv.slice(0, 2).join(" ")} is missing ${flag}`, async () => {
      const fetchImpl = mockFetch(() => jsonResponse({}));
      const result = await runCli([...argv, "--json"], { env, fetch: fetchImpl });
      assert.equal(result.code, 2);
      assert.match(result.stderr, new RegExp(`Missing ${flag}`));
      assert.match(result.stderr, new RegExp(`postshiba help ${argv[0]}`));
      assert.equal(fetchImpl.calls.length, 0);
    });
  }

  it("prompts for a missing required query flag in interactive mode", async () => {
    const prompts = fakePrompts({ text: ["ada@example.com"] });
    const fetchImpl = mockFetch(() => jsonResponse(fixture("recipient")));
    const result = await runCli(["recipients", "get"], { env, fetch: fetchImpl, prompts, isTTY: true });
    assert.equal(result.code, 0, result.stderr);
    assert.equal(lastCall(fetchImpl).url, `${BASE}/api/v1/teams/KjkAJW/recipients?email=ada%40example.com`);
  });

  it("rejects a query flag the action does not take", async () => {
    const fetchImpl = mockFetch(() => jsonResponse([]));
    const result = await runCli(["clusters", "list", "--email", "ada@example.com", "--json"], { env, fetch: fetchImpl });
    assert.equal(result.code, 2);
    assert.match(result.stderr, /clusters list does not take --email/);
    assert.equal(fetchImpl.calls.length, 0);
  });

  it("documents query flags in resource help", async () => {
    const recipients = await runCli(["help", "recipients"]);
    assert.match(recipients.stdout, /get --email VALUE/);
    const analytics = await runCli(["help", "analytics"]);
    assert.match(analytics.stdout, /\[--min-processed VALUE\]/);
    assert.match(analytics.stdout, /\[--compare\]/);
    const emails = await runCli(["help", "emails"]);
    assert.match(emails.stdout, /list-bulk \[--reference VALUE\]/);
    assert.match(emails.stdout, /X-Capsule-Cluster-Id/);
  });
});

describe("destructive catalog actions", () => {
  const destructive = [
    ["ip-pools", "delete", "PoOlIp"],
    ["ip-pools", "remove-ip", "PoOlIp"],
    ["ip-pools", "detach", "PoOlIp"],
    ["sending-domains", "flush-queue", "HsVtYk"],
    ["tenants", "suspend", "WbLcFd"],
    ["planned-sends", "cancel", "PlAnSd"],
    ["suppressions", "bulk-delete"],
    ["shield-sites", "rotate-secret", "ShLdSt"],
    ["shield-sites", "delete", "ShLdSt"],
  ];

  for (const argv of destructive) {
    it(`${argv[0]} ${argv[1]} refuses without --yes in plain mode`, async () => {
      const fetchImpl = mockFetch(() => jsonResponse({}));
      const args = findCommand(argv[0], argv[1]).data ? [...argv, "--data", "{}"] : argv;
      const result = await runCli([...args, "--json"], { env, fetch: fetchImpl });
      assert.equal(result.code, 2);
      assert.match(result.stderr, /--yes/);
      assert.equal(fetchImpl.calls.length, 0);
    });
  }

  it("asks before planned-sends cancel in interactive mode", async () => {
    const prompts = fakePrompts({ confirm: [false] });
    const fetchImpl = mockFetch(() => jsonResponse({}));
    const result = await runCli(["planned-sends", "cancel", "PlAnSd"], { env, fetch: fetchImpl, prompts, isTTY: true });
    assert.equal(result.code, 130);
    assert.ok(prompts.calls.includes("confirm"));
    assert.equal(fetchImpl.calls.length, 0);
  });

  it("keeps cancel-boost and other new actions free of the confirm", () => {
    assert.equal(findCommand("clusters", "cancel-boost").destructive, false);
    const flagged = commands.filter((row) => row.destructive).map((row) => `${row.resource} ${row.action}`);
    for (const name of ["tenants resume", "clusters reactivate", "ip-pools attach", "smtp-credentials enable", "webhooks send-test"]) {
      assert.ok(!flagged.includes(name), name);
    }
  });
});
