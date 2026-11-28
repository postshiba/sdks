package com.postshiba;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.io.InputStream;
import java.net.InetSocketAddress;
import java.net.http.HttpClient;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class PostShibaTest {
    private static final ObjectMapper MAPPER = new ObjectMapper();
    private static final Path CATALOG = Path.of("../../fixtures/catalog");

    private MockApi api;
    private PostShiba client;

    @BeforeEach
    void start() throws IOException {
        api = new MockApi();
        client = new PostShiba(
                "test-key",
                new PostShiba.Options().baseUrl(api.url()).teamId("KjkAJW").httpClient(HttpClient.newHttpClient())
        );
    }

    @AfterEach
    void stop() {
        api.close();
    }

    @Test
    void defaultBaseUrl() throws Exception {
        var field = PostShiba.class.getDeclaredField("baseUrl");
        field.setAccessible(true);
        assertEquals("https://app.postshiba.com", field.get(new PostShiba("key")));
    }

    @Test
    void bearerAndBaseUrlOverride() {
        api.respond(200, fixture("whoami"));
        JsonNode me = client.users.me();
        assertEquals("GET", api.last.method);
        assertEquals("/api/v1/users/me", api.last.path);
        assertEquals("Bearer test-key", api.last.header("Authorization"));
        assertEquals(api.url(), "http://127.0.0.1:" + api.port);
        assertEquals("Production", me.get("first_name").asText());
    }

    @Test
    void emailsSend() {
        api.respond(200, fixture("email_send_response"));
        JsonNode sent = client.emails.send(fixtureMap("email_send_request"));
        assertEquals("POST", api.last.method);
        assertEquals("/api/v1/emails", api.last.path);
        assertEquals(fixtureJson("email_send_request"), api.last.bodyJson());
        assertEquals(fixtureJson("email_send_response"), sent);
        assertTrue(sent.get("queued").asBoolean());
        assertNull(api.last.header("X-Capsule-Cluster-Id"));
    }

    @Test
    void emailsSendTemplate() {
        api.respond(200, fixture("email_send_template_response"));
        JsonNode sent = client.emails.send(fixtureMap("email_send_template_request"));
        assertEquals("POST", api.last.method);
        assertEquals("/api/v1/emails", api.last.path);
        assertEquals(fixtureJson("email_send_template_request"), api.last.bodyJson());
        assertEquals(fixtureJson("email_send_template_response"), sent);
    }

    @Test
    void emailsSendPinsCluster() {
        api.respond(200, fixture("email_send_response"));
        JsonNode sent = client.emails.send(
                fixtureMap("email_send_request"),
                new PostShiba.SendOptions().clusterId("NmQpXr")
        );
        assertEquals("POST", api.last.method);
        assertEquals("/api/v1/emails", api.last.path);
        assertEquals("NmQpXr", api.last.header("X-Capsule-Cluster-Id"));
        assertEquals(fixtureJson("email_send_response"), sent);
    }

    @Test
    void sendOnClusterIdempotencyAndSandbox() {
        api.respond(200, fixture("email_sandbox_response"));
        JsonNode sent = client.emails.sendOnCluster(
                "NmQpXr",
                fixtureMap("email_send_request"),
                new PostShiba.SendOnClusterOptions().idempotencyKey("idem-1").sandbox(true)
        );
        assertEquals("POST", api.last.method);
        assertEquals("/api/v1/teams/KjkAJW/clusters/NmQpXr/sends", api.last.path);
        assertEquals("idem-1", api.last.header("Idempotency-Key"));
        JsonNode body = api.last.bodyJson();
        assertTrue(body.get("sandbox").asBoolean());
        assertEquals("hello@mail.example.com", body.get("from").asText());
        assertEquals(fixtureJson("email_sandbox_response"), sent);
        assertFalse(sent.get("queued").asBoolean());
    }

    @Test
    void everyOperation() {
        record Op(String method, String path, String response, boolean array, String request, ThrowingConsumer<PostShiba> call) {}
        List<Op> ops = List.of(
                new Op("GET", "/api/v1/users/me", "whoami", false, null, c -> c.users.me()),
                new Op("POST", "/api/v1/emails", "email_send_response", false, "email_send_request",
                        c -> c.emails.send(fixtureMap("email_send_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/sends", "email_sandbox_response", false, null,
                        c -> c.emails.sendOnCluster("NmQpXr", fixtureMap("email_send_request"))),
                new Op("GET", "/api/v1/teams/KjkAJW/clusters", "cluster", true, null, c -> c.clusters.list()),
                new Op("GET", "/api/v1/clusters/NmQpXr", "cluster", false, null, c -> c.clusters.get("NmQpXr")),
                new Op("POST", "/api/v1/teams/KjkAJW/clusters", "cluster", false, "cluster_create_request",
                        c -> c.clusters.create(fixtureMap("cluster_create_request"))),
                new Op("PATCH", "/api/v1/clusters/NmQpXr", "cluster_updated", false, "cluster_update_request",
                        c -> c.clusters.update("NmQpXr", fixtureMap("cluster_update_request"))),
                new Op("POST", "/api/v1/clusters/NmQpXr/suspend", "cluster_suspended", false, null, c -> c.clusters.suspend("NmQpXr")),
                new Op("POST", "/api/v1/clusters/NmQpXr/resume", "cluster", false, null, c -> c.clusters.resume("NmQpXr")),
                new Op("DELETE", "/api/v1/clusters/NmQpXr", "cluster_deprovisioned", false, null, c -> c.clusters.delete("NmQpXr")),
                new Op("POST", "/api/v1/clusters/NmQpXr/boost", "cluster_boosted", false, "cluster_boost_request",
                        c -> c.clusters.boost("NmQpXr", fixtureMap("cluster_boost_request"))),
                new Op("POST", "/api/v1/clusters/NmQpXr/extend_boost", "cluster_boosted", false, "cluster_extend_boost_request",
                        c -> c.clusters.extendBoost("NmQpXr", fixtureMap("cluster_extend_boost_request"))),
                new Op("POST", "/api/v1/clusters/NmQpXr/cancel_boost", "cluster", false, null, c -> c.clusters.cancelBoost("NmQpXr")),
                new Op("GET", "/api/v1/teams/KjkAJW/network", "network", true, null, c -> c.network.list()),
                new Op("POST", "/api/v1/teams/KjkAJW/network", "network_assigned", false, "network_create_request",
                        c -> c.network.create(fixtureMap("network_create_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/network/assign", "network_dedicated", false, "network_create_request",
                        c -> c.network.assign(fixtureMap("network_create_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/network/unassign", "network", false, "network_create_request",
                        c -> c.network.unassign(fixtureMap("network_create_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/network/switch", "network_assigned", false, "network_create_request",
                        c -> c.network.switch_(fixtureMap("network_create_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/network/release", "network_released", false, "network_release_request",
                        c -> c.network.release(fixtureMap("network_release_request"))),
                new Op("GET", "/api/v1/teams/KjkAJW/sending_domains", "sending_domain", true, null, c -> c.sendingDomains.list()),
                new Op("GET", "/api/v1/sending_domains/HsVtYk", "sending_domain", false, null, c -> c.sendingDomains.get("HsVtYk")),
                new Op("POST", "/api/v1/teams/KjkAJW/sending_domains", "sending_domain", false, "sending_domain_create_request",
                        c -> c.sendingDomains.create(fixtureMap("sending_domain_create_request"))),
                new Op("PATCH", "/api/v1/sending_domains/HsVtYk", "sending_domain_updated", false, "sending_domain_update_request",
                        c -> c.sendingDomains.update("HsVtYk", fixtureMap("sending_domain_update_request"))),
                new Op("POST", "/api/v1/sending_domains/HsVtYk/refresh", "sending_domain", false, null, c -> c.sendingDomains.refresh("HsVtYk")),
                new Op("POST", "/api/v1/sending_domains/HsVtYk/verify", "sending_domain", false, null, c -> c.sendingDomains.verify("HsVtYk")),
                new Op("POST", "/api/v1/sending_domains/HsVtYk/suspend", "sending_domain_suspended", false, null,
                        c -> c.sendingDomains.suspend("HsVtYk")),
                new Op("POST", "/api/v1/sending_domains/HsVtYk/resume", "sending_domain", false, null, c -> c.sendingDomains.resume("HsVtYk")),
                new Op("POST", "/api/v1/sending_domains/HsVtYk/make_primary", "sending_domain_primary", false, null,
                        c -> c.sendingDomains.makePrimary("HsVtYk")),
                new Op("DELETE", "/api/v1/sending_domains/HsVtYk", "empty", false, null, c -> c.sendingDomains.delete("HsVtYk")),
                new Op("GET", "/api/v1/teams/KjkAJW/tenants", "tenant", true, null, c -> c.tenants.list()),
                new Op("GET", "/api/v1/tenants/WbLcFd", "tenant", false, null, c -> c.tenants.get("WbLcFd")),
                new Op("POST", "/api/v1/teams/KjkAJW/tenants", "tenant", false, "tenant_create_request",
                        c -> c.tenants.create(fixtureMap("tenant_create_request"))),
                new Op("DELETE", "/api/v1/tenants/WbLcFd", "empty", false, null, c -> c.tenants.delete("WbLcFd")),
                new Op("GET", "/api/v1/teams/KjkAJW/inboxes", "inbox_index", true, null, c -> c.inboxes.list()),
                new Op("GET", "/api/v1/inboxes/PqRzMn", "inbox", false, null, c -> c.inboxes.get("PqRzMn")),
                new Op("POST", "/api/v1/teams/KjkAJW/inboxes", "inbox", false, "inbox_create_request",
                        c -> c.inboxes.create(fixtureMap("inbox_create_request"))),
                new Op("POST", "/api/v1/inboxes/PqRzMn/verify", "inbox_index", false, null, c -> c.inboxes.verify("PqRzMn")),
                new Op("DELETE", "/api/v1/inboxes/PqRzMn", "inbox_index", false, null, c -> c.inboxes.delete("PqRzMn")),
                new Op("GET", "/api/v1/inboxes/PqRzMn/inbound_messages", "message", true, null, c -> c.messages.list("PqRzMn")),
                new Op("GET", "/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu", "message_show", false, null, c -> c.messages.get("PqRzMn", "GxTyVu")),
                new Op("GET", "/api/v1/teams/KjkAJW/message_events", "event", true, null, c -> c.events.listTeam()),
                new Op("GET", "/api/v1/teams/KjkAJW/clusters/NmQpXr/message_events", "event", true, null, c -> c.events.list("NmQpXr")),
                new Op("GET", "/api/v1/message_events/JkLmNp", "event", false, null, c -> c.events.get("JkLmNp")),
                new Op("POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials", "smtp_credential_create", false,
                        "smtp_credential_create_request",
                        c -> c.smtpCredentials.create("NmQpXr", fixtureMap("smtp_credential_create_request"))),
                new Op("DELETE", "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq", "smtp_credential_deleted", false, null,
                        c -> c.smtpCredentials.delete("NmQpXr", "RvWsXq")),
                new Op("GET", "/api/v1/teams/KjkAJW/webhook_endpoints", "webhook", true, null, c -> c.webhooks.list()),
                new Op("GET", "/api/v1/webhook_endpoints/CdFgHj", "webhook_show", false, null, c -> c.webhooks.get("CdFgHj")),
                new Op("POST", "/api/v1/teams/KjkAJW/webhook_endpoints", "webhook_show", false, "webhook_create_request",
                        c -> c.webhooks.create(fixtureMap("webhook_create_request"))),
                new Op("PATCH", "/api/v1/webhook_endpoints/CdFgHj", "webhook", false, "webhook_update_request",
                        c -> c.webhooks.update("CdFgHj", fixtureMap("webhook_update_request"))),
                new Op("DELETE", "/api/v1/webhook_endpoints/CdFgHj", "empty", false, null, c -> c.webhooks.delete("CdFgHj")),
                new Op("GET", "/api/v1/teams/KjkAJW/templates", "template", true, null, c -> c.templates.list()),
                new Op("GET", "/api/v1/templates/TpLmQr", "template", false, null, c -> c.templates.get("TpLmQr")),
                new Op("POST", "/api/v1/teams/KjkAJW/templates", "template", false, "template_create_request",
                        c -> c.templates.create(fixtureMap("template_create_request"))),
                new Op("PATCH", "/api/v1/templates/TpLmQr", "template_updated", false, "template_update_request",
                        c -> c.templates.update("TpLmQr", fixtureMap("template_update_request"))),
                new Op("POST", "/api/v1/templates/TpLmQr/publish", "template", false, null, c -> c.templates.publish("TpLmQr")),
                new Op("POST", "/api/v1/templates/TpLmQr/duplicate", "template_duplicated", false, null, c -> c.templates.duplicate("TpLmQr")),
                new Op("DELETE", "/api/v1/templates/TpLmQr", "empty", false, null, c -> c.templates.delete("TpLmQr")),
                new Op("GET", "/api/v1/teams/KjkAJW/suppressions", "suppression", true, null, c -> c.suppressions.list()),
                new Op("POST", "/api/v1/teams/KjkAJW/suppressions", "suppression", false, "suppression_create_request",
                        c -> c.suppressions.create(fixtureMap("suppression_create_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/suppressions/import", "suppression_import", false, "suppression_import_request",
                        c -> c.suppressions.import_(fixtureMap("suppression_import_request"))),
                new Op("DELETE", "/api/v1/suppressions/YtReWq", "empty", false, null, c -> c.suppressions.delete("YtReWq")),
                new Op("GET", "/api/v1/teams/KjkAJW/firewall", "firewall", false, null, c -> c.firewall.get()),
                new Op("PATCH", "/api/v1/teams/KjkAJW/firewall", "firewall", false, "firewall_update_request",
                        c -> c.firewall.update(fixtureMap("firewall_update_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/firewall_entries", "firewall_entry", false, "firewall_entry_create_request",
                        c -> c.firewall.addEntry(fixtureMap("firewall_entry_create_request"))),
                new Op("DELETE", "/api/v1/firewall_entries/BnMkLo", "empty", false, null, c -> c.firewall.deleteEntry("BnMkLo"))
        );

        List<String> names = new ArrayList<>();
        for (Op op : ops) {
            names.add(op.method + " " + op.path);
            JsonNode expected = op.array ? arrayOf(op.response) : fixtureJson(op.response);
            api.respond(200, expected.toString());
            JsonNode actual = op.call.accept(client);
            assertEquals(op.method, api.last.method, op.path);
            assertEquals(op.path, api.last.path);
            assertEquals("Bearer test-key", api.last.header("Authorization"));
            assertEquals(expected, actual, op.path);
            if (op.request != null) {
                assertEquals(fixtureJson(op.request), api.last.bodyJson(), op.path);
            }
        }
        assertEquals(65, names.size());
    }

    @Test
    void everyCatalogOperation() {
        record Op(String method, String path, String query, String response, String request, ThrowingConsumer<PostShiba> call) {}
        List<Op> ops = List.of(
                new Op("POST", "/api/v1/emails/bulk", null, "bulk_send_accepted", "bulk_send_request",
                        c -> c.emails.sendBulk(fixtureMap("bulk_send_request"))),
                new Op("GET", "/api/v1/emails/bulk", "reference=invites-2026-11-28", "bulk_send_list", null,
                        c -> c.emails.listBulk(new PostShiba.ListBulkOptions().reference("invites-2026-11-28"))),
                new Op("GET", "/api/v1/emails/bulk/bLkSnD", null, "bulk_send", null, c -> c.emails.getBulk("bLkSnD")),
                new Op("POST", "/api/v1/clusters/NmQpXr/reactivate", null, "cluster_reactivated", null,
                        c -> c.clusters.reactivate("NmQpXr")),
                new Op("PATCH", "/api/v1/clusters/NmQpXr/auto_boost", null, "cluster_auto_boost", "cluster_auto_boost_request",
                        c -> c.clusters.setAutoBoost("NmQpXr", fixtureMap("cluster_auto_boost_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/network/warmup", null, "network_warmup", "network_warmup_request",
                        c -> c.network.warmup(fixtureMap("network_warmup_request"))),
                new Op("GET", "/api/v1/teams/KjkAJW/ip_pools", "classification=bulk", "ip_pool_list", null,
                        c -> c.ipPools.list(new PostShiba.IpPoolListOptions().classification("bulk"))),
                new Op("GET", "/api/v1/ip_pools/PoOlIp", null, "ip_pool", null, c -> c.ipPools.get("PoOlIp")),
                new Op("POST", "/api/v1/teams/KjkAJW/ip_pools", null, "ip_pool_created", "ip_pool_create_request",
                        c -> c.ipPools.create(fixtureMap("ip_pool_create_request"))),
                new Op("PATCH", "/api/v1/ip_pools/PoOlIp", null, "ip_pool_updated", "ip_pool_update_request",
                        c -> c.ipPools.update("PoOlIp", fixtureMap("ip_pool_update_request"))),
                new Op("DELETE", "/api/v1/ip_pools/PoOlIp", null, "ip_pool_deleted", null, c -> c.ipPools.delete("PoOlIp")),
                new Op("POST", "/api/v1/ip_pools/PoOlIp/add_ip", null, "ip_pool_ip_added", "ip_pool_add_ip_request",
                        c -> c.ipPools.addIp("PoOlIp", fixtureMap("ip_pool_add_ip_request"))),
                new Op("POST", "/api/v1/ip_pools/PoOlIp/remove_ip", null, "ip_pool_ip_removed", "ip_pool_remove_ip_request",
                        c -> c.ipPools.removeIp("PoOlIp", fixtureMap("ip_pool_remove_ip_request"))),
                new Op("POST", "/api/v1/ip_pools/PoOlIp/attach", null, "ip_pool_attached", "ip_pool_attach_request",
                        c -> c.ipPools.attach("PoOlIp", fixtureMap("ip_pool_attach_request"))),
                new Op("POST", "/api/v1/ip_pools/PoOlIp/detach", null, "ip_pool_detached", "ip_pool_attach_request",
                        c -> c.ipPools.detach("PoOlIp", fixtureMap("ip_pool_attach_request"))),
                new Op("POST", "/api/v1/sending_domains/HsVtYk/flush_queue", null, "sending_domain_flushed", null,
                        c -> c.sendingDomains.flushQueue("HsVtYk")),
                new Op("POST", "/api/v1/sending_domains/HsVtYk/move", null, "sending_domain_moved", "sending_domain_move_request",
                        c -> c.sendingDomains.move("HsVtYk", fixtureMap("sending_domain_move_request"))),
                new Op("POST", "/api/v1/sending_domains/HsVtYk/can_i_send_this", null, "can_i_send_this_started", null,
                        c -> c.sendingDomains.canISendThis("HsVtYk")),
                new Op("GET", "/api/v1/sending_domains/HsVtYk/can_i_send_this", "token=tok_cist", "can_i_send_this_ready", null,
                        c -> c.sendingDomains.canISendThisResult("HsVtYk", "tok_cist")),
                new Op("PATCH", "/api/v1/tenants/WbLcFd", null, "tenant_updated", "tenant_update_request",
                        c -> c.tenants.update("WbLcFd", fixtureMap("tenant_update_request"))),
                new Op("POST", "/api/v1/tenants/WbLcFd/suspend", null, "tenant_suspended", null, c -> c.tenants.suspend("WbLcFd")),
                new Op("POST", "/api/v1/tenants/WbLcFd/resume", null, "tenant_resumed", null, c -> c.tenants.resume("WbLcFd")),
                new Op("PATCH", "/api/v1/inboxes/PqRzMn", null, "inbox_updated", "inbox_update_request",
                        c -> c.inboxes.update("PqRzMn", fixtureMap("inbox_update_request"))),
                new Op("GET", "/api/v1/teams/KjkAJW/outbound_messages", "q=receipt&before=OuTbMs&limit=25", "outbound_message_list", null,
                        c -> c.outboundMessages.list(
                                new PostShiba.OutboundMessageListOptions().q("receipt").before("OuTbMs").limit(25))),
                new Op("GET", "/api/v1/outbound_messages/OuTbMs", null, "outbound_message", null, c -> c.outboundMessages.get("OuTbMs")),
                new Op("GET", "/api/v1/teams/KjkAJW/outbound_retention", null, "outbound_retention", null, c -> c.outboundRetention.get()),
                new Op("PATCH", "/api/v1/teams/KjkAJW/outbound_retention", null, "outbound_retention_updated",
                        "outbound_retention_update_request",
                        c -> c.outboundRetention.update(fixtureMap("outbound_retention_update_request"))),
                new Op("GET", "/api/v1/teams/KjkAJW/dkim_signing", null, "dkim_signing", null, c -> c.dkimSigning.get()),
                new Op("PATCH", "/api/v1/teams/KjkAJW/dkim_signing", null, "dkim_signing_updated", "dkim_signing_update_request",
                        c -> c.dkimSigning.update(fixtureMap("dkim_signing_update_request"))),
                new Op("GET", "/api/v1/teams/KjkAJW/recipients", "email=dest%40example.com", "recipient", null,
                        c -> c.recipients.get("dest@example.com")),
                new Op("GET", "/api/v1/teams/KjkAJW/analytics",
                        "since=2026-09-15T12%3A00%3A00Z&until=2026-09-16T12%3A00%3A00Z&dimension=mx_provider&min_processed=10"
                                + "&compare=true&compare_since=2026-09-14T12%3A00%3A00Z&compare_until=2026-09-15T12%3A00%3A00Z",
                        "analytics", null,
                        c -> c.analytics.get(new PostShiba.AnalyticsOptions()
                                .since("2026-09-15T12:00:00Z")
                                .until("2026-09-16T12:00:00Z")
                                .dimension("mx_provider")
                                .minProcessed(10)
                                .compare(true)
                                .compareSince("2026-09-14T12:00:00Z")
                                .compareUntil("2026-09-15T12:00:00Z"))),
                new Op("GET", "/api/v1/teams/KjkAJW/status", null, "status", null, c -> c.status.get()),
                new Op("GET", "/api/v1/teams/KjkAJW/planned_sends", null, "planned_send_list", null, c -> c.plannedSends.list()),
                new Op("GET", "/api/v1/planned_sends/PlAnSd", null, "planned_send", null, c -> c.plannedSends.get("PlAnSd")),
                new Op("POST", "/api/v1/teams/KjkAJW/planned_sends", null, "planned_send_created", "planned_send_create_request",
                        c -> c.plannedSends.create(fixtureMap("planned_send_create_request"))),
                new Op("DELETE", "/api/v1/planned_sends/PlAnSd", null, "planned_send_cancelled", null, c -> c.plannedSends.cancel("PlAnSd")),
                new Op("GET", "/api/v1/teams/KjkAJW/support_tickets", "all=true", "support_ticket_list", null,
                        c -> c.supportTickets.list(new PostShiba.SupportTicketListOptions().all(true))),
                new Op("GET", "/api/v1/support_tickets/SuPtKt", null, "support_ticket", null, c -> c.supportTickets.get("SuPtKt")),
                new Op("POST", "/api/v1/teams/KjkAJW/support_tickets", null, "support_ticket_created", "support_ticket_create_request",
                        c -> c.supportTickets.create(fixtureMap("support_ticket_create_request"))),
                new Op("POST", "/api/v1/support_tickets/SuPtKt/reply", null, "support_ticket_replied", "support_ticket_reply_request",
                        c -> c.supportTickets.reply("SuPtKt", fixtureMap("support_ticket_reply_request"))),
                new Op("POST", "/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq/enable", null, "smtp_credential_enabled", null,
                        c -> c.smtpCredentials.enable("NmQpXr", "RvWsXq")),
                new Op("POST", "/api/v1/webhook_endpoints/CdFgHj/send_test", null, "webhook_send_test", null,
                        c -> c.webhooks.sendTest("CdFgHj")),
                new Op("POST", "/api/v1/teams/KjkAJW/suppressions/bulk_delete", null, "suppression_bulk_delete",
                        "suppression_bulk_delete_request",
                        c -> c.suppressions.bulkDelete(fixtureMap("suppression_bulk_delete_request"))),
                new Op("GET", "/api/v1/teams/KjkAJW/shield_sites", null, "shield_site_list", null, c -> c.shieldSites.list()),
                new Op("GET", "/api/v1/shield_sites/ShLdSt", null, "shield_site", null, c -> c.shieldSites.get("ShLdSt")),
                new Op("POST", "/api/v1/teams/KjkAJW/shield_sites", null, "shield_site_created", "shield_site_create_request",
                        c -> c.shieldSites.create(fixtureMap("shield_site_create_request"))),
                new Op("PATCH", "/api/v1/shield_sites/ShLdSt", null, "shield_site_updated", "shield_site_update_request",
                        c -> c.shieldSites.update("ShLdSt", fixtureMap("shield_site_update_request"))),
                new Op("POST", "/api/v1/shield_sites/ShLdSt/rotate_secret", null, "shield_site_rotated", null,
                        c -> c.shieldSites.rotateSecret("ShLdSt")),
                new Op("DELETE", "/api/v1/shield_sites/ShLdSt", null, "empty", null, c -> c.shieldSites.delete("ShLdSt"))
        );

        for (Op op : ops) {
            JsonNode expected = fixtureJson(op.response);
            api.respond(200, expected.toString());
            JsonNode actual = op.call.accept(client);
            assertEquals(op.method, api.last.method, op.path);
            assertEquals(op.path, api.last.path);
            assertEquals(op.query, api.last.query, op.path);
            assertEquals("Bearer test-key", api.last.header("Authorization"));
            assertEquals(expected, actual, op.path);
            if (op.request != null) {
                assertEquals(fixtureJson(op.request), api.last.bodyJson(), op.path);
            } else {
                assertEquals("", api.last.body, op.path);
            }
        }
        // 49 here, plus outboundMessages.raw and outboundMessages.downloadAttachment below: 51 new operations.
        assertEquals(49, ops.size());
    }

    @Test
    void sendBulkPinsClusterWithoutIdempotencyKey() {
        api.respond(202, fixture("bulk_send_accepted"));
        JsonNode accepted = client.emails.sendBulk(
                fixtureMap("bulk_send_request"),
                new PostShiba.SendOptions().clusterId("NmQpXr")
        );
        assertEquals("POST", api.last.method);
        assertEquals("/api/v1/emails/bulk", api.last.path);
        assertEquals("NmQpXr", api.last.header("X-Capsule-Cluster-Id"));
        assertNull(api.last.header("Idempotency-Key"));
        assertEquals(fixtureJson("bulk_send_request"), api.last.bodyJson());
        assertEquals(fixtureJson("bulk_send_accepted"), accepted);

        api.respond(202, fixture("bulk_send_accepted"));
        client.emails.sendBulk(fixtureMap("bulk_send_request"));
        assertNull(api.last.header("X-Capsule-Cluster-Id"));
    }

    @Test
    void optionalQueryParamsAreOmitted() {
        api.respond(200, fixture("bulk_send_list"));
        client.emails.listBulk();
        assertEquals("/api/v1/emails/bulk", api.last.path);
        assertNull(api.last.query);

        api.respond(200, fixture("ip_pool_list"));
        client.ipPools.list(new PostShiba.IpPoolListOptions());
        assertNull(api.last.query);

        api.respond(200, fixture("outbound_message_list"));
        client.outboundMessages.list(new PostShiba.OutboundMessageListOptions().limit(5));
        assertEquals("limit=5", api.last.query);

        api.respond(200, fixture("analytics"));
        client.analytics.get(new PostShiba.AnalyticsOptions().compare(false));
        assertEquals("compare=false", api.last.query);

        api.respond(200, fixture("support_ticket_list"));
        client.supportTickets.list();
        assertNull(api.last.query);
    }

    @Test
    void requiredQueryParamsRaise() {
        IllegalArgumentException email = assertThrows(IllegalArgumentException.class, () -> client.recipients.get(null));
        assertEquals("email is required", email.getMessage());
        IllegalArgumentException token = assertThrows(
                IllegalArgumentException.class,
                () -> client.sendingDomains.canISendThisResult("HsVtYk", "")
        );
        assertEquals("token is required", token.getMessage());
    }

    @Test
    void outboundMessageRaw() {
        String eml = "From: hello@mail.example.com\r\nTo: you@example.com\r\nSubject: Your receipt\r\n\r\nhello\r\n";
        api.respondBytes(200, eml.getBytes(StandardCharsets.UTF_8), "message/rfc822");
        String raw = client.outboundMessages.raw("OuTbMs");
        assertEquals("GET", api.last.method);
        assertEquals("/api/v1/outbound_messages/OuTbMs/raw", api.last.path);
        assertEquals(eml, raw);
    }

    @Test
    void outboundMessageDownloadAttachmentPath() {
        api.respondBytes(200, "PNG".getBytes(StandardCharsets.UTF_8), "image/png");
        byte[] bytes = client.outboundMessages.downloadAttachment("OuTbMs", 1);
        assertEquals("GET", api.last.method);
        assertEquals("/api/v1/outbound_messages/OuTbMs/attachments/1", api.last.path);
        assertArrayEquals("PNG".getBytes(StandardCharsets.UTF_8), bytes);
    }

    @Test
    void downloadAttachmentPath() {
        api.respondBytes(200, "PNG".getBytes(StandardCharsets.UTF_8), "image/png");
        byte[] bytes = client.messages.downloadAttachment("PqRzMn", "GxTyVu", 1);
        assertEquals("GET", api.last.method);
        assertEquals("/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu/attachments/1", api.last.path);
        assertArrayEquals("PNG".getBytes(StandardCharsets.UTF_8), bytes);
    }

    @Test
    void error403() {
        api.respond(403, fixture("error_403"));
        ApiError error = assertThrows(ApiError.class, () -> client.clusters.list());
        JsonNode expected = fixtureJson("error_403");
        assertEquals(expected.get("error").asText(), error.error);
        assertEquals(expected.get("field").asText(), error.field);
        assertEquals(expected.get("message").asText(), error.message);
    }

    @Test
    void error422() {
        api.respond(422, fixture("error_422"));
        ApiError error = assertThrows(ApiError.class, () -> client.emails.send(fixtureMap("email_send_request")));
        JsonNode expected = fixtureJson("error_422");
        assertEquals(expected.get("error").asText(), error.error);
        assertEquals(expected.get("field").asText(), error.field);
        assertEquals(expected.get("message").asText(), error.message);
    }

    @Test
    void webhookVerifyAcceptAndReject() {
        JsonNode fixture = fixtureJson("webhook_verify");
        String secret = fixture.get("secret").asText();
        String timestamp = fixture.get("timestamp").asText();
        String body = fixture.get("body").asText();
        String signature = fixture.get("signature").asText();
        assertTrue(client.webhooks.verify(secret, timestamp, body, signature));
        assertTrue(client.webhooks.verify(secret, timestamp, body, signature.substring("sha256=".length())));
        assertFalse(client.webhooks.verify(secret, timestamp, body, "sha256=00"));
        assertFalse(client.webhooks.verify(secret, timestamp, "[{\"event\":\"dropped\"}]", signature));
    }

    @Test
    void smtpPasswordOnCreateOnly() {
        api.respond(200, fixture("smtp_credential_create"));
        JsonNode created = client.smtpCredentials.create("NmQpXr", fixtureMap("smtp_credential_create_request"));
        assertEquals("once-only-password", created.get("password").asText());

        api.respond(200, fixture("smtp_credential_deleted"));
        JsonNode deleted = client.smtpCredentials.delete("NmQpXr", "RvWsXq");
        assertFalse(deleted.has("password"));
        assertEquals("smtp_9", deleted.get("username").asText());
    }

    @Test
    void webhookSecretOnGetAndCreateOnly() {
        api.respond(200, arrayOf("webhook").toString());
        JsonNode listed = client.webhooks.list();
        assertFalse(listed.get(0).has("secret"));

        api.respond(200, fixture("webhook_show"));
        JsonNode shown = client.webhooks.get("CdFgHj");
        assertEquals("hex-secret", shown.get("secret").asText());

        api.respond(200, fixture("webhook_show"));
        JsonNode created = client.webhooks.create(fixtureMap("webhook_create_request"));
        assertEquals("hex-secret", created.get("secret").asText());

        api.respond(200, fixture("webhook"));
        JsonNode updated = client.webhooks.update("CdFgHj", fixtureMap("webhook_update_request"));
        assertEquals(fixtureJson("webhook"), updated);
        assertFalse(updated.has("secret"));
    }

    @Test
    void missingTeamId() {
        PostShiba bare = new PostShiba("test-key", new PostShiba.Options().baseUrl(api.url()));
        IllegalStateException error = assertThrows(IllegalStateException.class, bare.clusters::list);
        assertEquals("team id is required", error.getMessage());
    }

    @Test
    void apiErrorIsRuntimeException() {
        assertInstanceOf(RuntimeException.class, new ApiError("invalid", "from", "nope"));
        assertNull(new ApiError("x", null, null).field);
    }

    private static String fixture(String name) {
        try {
            return Files.readString(CATALOG.resolve(name + ".json"));
        } catch (IOException e) {
            throw new RuntimeException(e);
        }
    }

    private static JsonNode fixtureJson(String name) {
        try {
            return MAPPER.readTree(fixture(name));
        } catch (IOException e) {
            throw new RuntimeException(e);
        }
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> fixtureMap(String name) {
        try {
            return MAPPER.readValue(fixture(name), Map.class);
        } catch (IOException e) {
            throw new RuntimeException(e);
        }
    }

    private static JsonNode arrayOf(String name) {
        return MAPPER.createArrayNode().add(fixtureJson(name));
    }

    @FunctionalInterface
    private interface ThrowingConsumer<T> {
        JsonNode accept(T value);
    }

    private static final class Recorded {
        final String method;
        final String path;
        final String query;
        final Map<String, List<String>> headers;
        final String body;

        Recorded(HttpExchange exchange) throws IOException {
            this.method = exchange.getRequestMethod();
            this.path = exchange.getRequestURI().getPath();
            this.query = exchange.getRequestURI().getRawQuery();
            this.headers = exchange.getRequestHeaders();
            try (InputStream in = exchange.getRequestBody()) {
                this.body = new String(in.readAllBytes(), StandardCharsets.UTF_8);
            }
        }

        String header(String name) {
            List<String> values = headers.get(name);
            return values == null || values.isEmpty() ? null : values.get(0);
        }

        JsonNode bodyJson() {
            try {
                return MAPPER.readTree(body);
            } catch (IOException e) {
                throw new RuntimeException(e);
            }
        }
    }

    private static final class MockApi implements AutoCloseable {
        final HttpServer server;
        final int port;
        volatile Recorded last;
        volatile int status = 200;
        volatile byte[] response = "{}".getBytes(StandardCharsets.UTF_8);
        volatile String contentType = "application/json";

        MockApi() throws IOException {
            server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.createContext("/", this::handle);
            server.start();
            port = server.getAddress().getPort();
        }

        String url() {
            return "http://127.0.0.1:" + port;
        }

        void respond(int status, String body) {
            this.status = status;
            this.response = body.getBytes(StandardCharsets.UTF_8);
            this.contentType = "application/json";
        }

        void respondBytes(int status, byte[] body, String contentType) {
            this.status = status;
            this.response = body;
            this.contentType = contentType;
        }

        private void handle(HttpExchange exchange) throws IOException {
            last = new Recorded(exchange);
            exchange.getResponseHeaders().set("Content-Type", contentType);
            exchange.sendResponseHeaders(status, response.length);
            exchange.getResponseBody().write(response);
            exchange.close();
        }

        @Override
        public void close() {
            server.stop(0);
        }
    }
}
