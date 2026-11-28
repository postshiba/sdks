package com.postshiba;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.InvalidKeyException;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Duration;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;

public final class PostShiba {
    public static final String DEFAULT_BASE_URL = "https://app.postshiba.com";
    private static final ObjectMapper MAPPER = new ObjectMapper();

    private final String apiKey;
    private final String baseUrl;
    private final String teamId;
    private final HttpClient httpClient;

    public final Users users = new Users();
    public final Emails emails = new Emails();
    public final Clusters clusters = new Clusters();
    public final Network network = new Network();
    public final SendingDomains sendingDomains = new SendingDomains();
    public final Tenants tenants = new Tenants();
    public final Inboxes inboxes = new Inboxes();
    public final Messages messages = new Messages();
    public final Events events = new Events();
    public final SmtpCredentials smtpCredentials = new SmtpCredentials();
    public final Webhooks webhooks = new Webhooks();
    public final Templates templates = new Templates();
    public final Suppressions suppressions = new Suppressions();
    public final Firewall firewall = new Firewall();
    public final IpPools ipPools = new IpPools();
    public final OutboundMessages outboundMessages = new OutboundMessages();
    public final OutboundRetention outboundRetention = new OutboundRetention();
    public final DkimSigning dkimSigning = new DkimSigning();
    public final Recipients recipients = new Recipients();
    public final Analytics analytics = new Analytics();
    public final Status status = new Status();
    public final PlannedSends plannedSends = new PlannedSends();
    public final SupportTickets supportTickets = new SupportTickets();
    public final ShieldSites shieldSites = new ShieldSites();

    public PostShiba(String apiKey) {
        this(apiKey, new Options());
    }

    public PostShiba(String apiKey, Options options) {
        this.apiKey = Objects.requireNonNull(apiKey, "apiKey");
        Options opts = options == null ? new Options() : options;
        String url = opts.baseUrl == null || opts.baseUrl.isEmpty() ? DEFAULT_BASE_URL : opts.baseUrl;
        this.baseUrl = trimTrailingSlash(url);
        this.teamId = opts.teamId;
        this.httpClient = opts.httpClient == null
                ? HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(30)).build()
                : opts.httpClient;
    }

    public static final class Options {
        String baseUrl;
        String teamId;
        HttpClient httpClient;

        public Options baseUrl(String baseUrl) {
            this.baseUrl = baseUrl;
            return this;
        }

        public Options teamId(String teamId) {
            this.teamId = teamId;
            return this;
        }

        public Options httpClient(HttpClient httpClient) {
            this.httpClient = httpClient;
            return this;
        }
    }

    public static final class SendOptions {
        public String clusterId;

        public SendOptions clusterId(String clusterId) {
            this.clusterId = clusterId;
            return this;
        }
    }

    public static final class SendOnClusterOptions {
        public String idempotencyKey;
        public boolean sandbox;

        public SendOnClusterOptions idempotencyKey(String idempotencyKey) {
            this.idempotencyKey = idempotencyKey;
            return this;
        }

        public SendOnClusterOptions sandbox(boolean sandbox) {
            this.sandbox = sandbox;
            return this;
        }
    }

    public static final class ListBulkOptions {
        public String reference;

        public ListBulkOptions reference(String reference) {
            this.reference = reference;
            return this;
        }
    }

    public static final class IpPoolListOptions {
        public String classification;

        public IpPoolListOptions classification(String classification) {
            this.classification = classification;
            return this;
        }
    }

    public static final class OutboundMessageListOptions {
        public String q;
        public String before;
        public Integer limit;

        public OutboundMessageListOptions q(String q) {
            this.q = q;
            return this;
        }

        public OutboundMessageListOptions before(String before) {
            this.before = before;
            return this;
        }

        public OutboundMessageListOptions limit(int limit) {
            this.limit = limit;
            return this;
        }
    }

    public static final class AnalyticsOptions {
        public String since;
        public String until;
        public String dimension;
        public Integer minProcessed;
        public Boolean compare;
        public String compareSince;
        public String compareUntil;

        public AnalyticsOptions since(String since) {
            this.since = since;
            return this;
        }

        public AnalyticsOptions until(String until) {
            this.until = until;
            return this;
        }

        public AnalyticsOptions dimension(String dimension) {
            this.dimension = dimension;
            return this;
        }

        public AnalyticsOptions minProcessed(int minProcessed) {
            this.minProcessed = minProcessed;
            return this;
        }

        public AnalyticsOptions compare(boolean compare) {
            this.compare = compare;
            return this;
        }

        public AnalyticsOptions compareSince(String compareSince) {
            this.compareSince = compareSince;
            return this;
        }

        public AnalyticsOptions compareUntil(String compareUntil) {
            this.compareUntil = compareUntil;
            return this;
        }
    }

    public static final class SupportTicketListOptions {
        public Boolean all;

        public SupportTicketListOptions all(boolean all) {
            this.all = all;
            return this;
        }
    }

    public final class Users {
        public JsonNode me() {
            return request("GET", "/api/v1/users/me", null, null);
        }
    }

    public final class Emails {
        public JsonNode send(Object body) {
            return send(body, null);
        }

        public JsonNode send(Object body, SendOptions options) {
            Map<String, String> headers = null;
            if (options != null && options.clusterId != null && !options.clusterId.isEmpty()) {
                headers = Map.of("X-Capsule-Cluster-Id", options.clusterId);
            }
            return request("POST", "/api/v1/emails", body, headers);
        }

        public JsonNode sendOnCluster(String clusterId, Object body) {
            return sendOnCluster(clusterId, body, null);
        }

        public JsonNode sendOnCluster(String clusterId, Object body, SendOnClusterOptions options) {
            Object payload = body;
            Map<String, String> headers = null;
            if (options != null) {
                if (options.sandbox) {
                    payload = withSandbox(body);
                }
                if (options.idempotencyKey != null && !options.idempotencyKey.isEmpty()) {
                    headers = Map.of("Idempotency-Key", options.idempotencyKey);
                }
            }
            return request("POST", teamsPath("/clusters/" + id(clusterId) + "/sends"), payload, headers);
        }

        public JsonNode sendBulk(Object body) {
            return sendBulk(body, null);
        }

        public JsonNode sendBulk(Object body, SendOptions options) {
            Map<String, String> headers = null;
            if (options != null && options.clusterId != null && !options.clusterId.isEmpty()) {
                headers = Map.of("X-Capsule-Cluster-Id", options.clusterId);
            }
            return request("POST", "/api/v1/emails/bulk", body, headers);
        }

        public JsonNode listBulk() {
            return listBulk(null);
        }

        public JsonNode listBulk(ListBulkOptions options) {
            Map<String, Object> query = new LinkedHashMap<>();
            if (options != null) {
                query.put("reference", options.reference);
            }
            return request("GET", "/api/v1/emails/bulk" + query(query), null, null);
        }

        public JsonNode getBulk(String id) {
            return request("GET", "/api/v1/emails/bulk/" + id(id), null, null);
        }
    }

    public final class Clusters {
        public JsonNode list() {
            return request("GET", teamsPath("/clusters"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/clusters/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/clusters"), body, null);
        }

        public JsonNode update(String id, Object body) {
            return request("PATCH", "/api/v1/clusters/" + id(id), body, null);
        }

        public JsonNode suspend(String id) {
            return request("POST", "/api/v1/clusters/" + id(id) + "/suspend", null, null);
        }

        public JsonNode resume(String id) {
            return request("POST", "/api/v1/clusters/" + id(id) + "/resume", null, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/clusters/" + id(id), null, null);
        }

        public JsonNode boost(String id, Object body) {
            return request("POST", "/api/v1/clusters/" + id(id) + "/boost", body, null);
        }

        public JsonNode extendBoost(String id, Object body) {
            return request("POST", "/api/v1/clusters/" + id(id) + "/extend_boost", body, null);
        }

        public JsonNode cancelBoost(String id) {
            return request("POST", "/api/v1/clusters/" + id(id) + "/cancel_boost", null, null);
        }

        public JsonNode reactivate(String id) {
            return request("POST", "/api/v1/clusters/" + id(id) + "/reactivate", null, null);
        }

        public JsonNode setAutoBoost(String id, Object body) {
            return request("PATCH", "/api/v1/clusters/" + id(id) + "/auto_boost", body, null);
        }
    }

    public final class Network {
        public JsonNode list() {
            return request("GET", teamsPath("/network"), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/network"), body, null);
        }

        public JsonNode assign(Object body) {
            return request("POST", teamsPath("/network/assign"), body, null);
        }

        public JsonNode unassign(Object body) {
            return request("POST", teamsPath("/network/unassign"), body, null);
        }

        public JsonNode switch_(Object body) {
            return request("POST", teamsPath("/network/switch"), body, null);
        }

        public JsonNode release(Object body) {
            return request("POST", teamsPath("/network/release"), body, null);
        }

        public JsonNode warmup(Object body) {
            return request("POST", teamsPath("/network/warmup"), body, null);
        }
    }

    public final class IpPools {
        public JsonNode list() {
            return list(null);
        }

        public JsonNode list(IpPoolListOptions options) {
            Map<String, Object> query = new LinkedHashMap<>();
            if (options != null) {
                query.put("classification", options.classification);
            }
            return request("GET", teamsPath("/ip_pools") + query(query), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/ip_pools/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/ip_pools"), body, null);
        }

        public JsonNode update(String id, Object body) {
            return request("PATCH", "/api/v1/ip_pools/" + id(id), body, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/ip_pools/" + id(id), null, null);
        }

        public JsonNode addIp(String id, Object body) {
            return request("POST", "/api/v1/ip_pools/" + id(id) + "/add_ip", body, null);
        }

        public JsonNode removeIp(String id, Object body) {
            return request("POST", "/api/v1/ip_pools/" + id(id) + "/remove_ip", body, null);
        }

        public JsonNode attach(String id, Object body) {
            return request("POST", "/api/v1/ip_pools/" + id(id) + "/attach", body, null);
        }

        public JsonNode detach(String id, Object body) {
            return request("POST", "/api/v1/ip_pools/" + id(id) + "/detach", body, null);
        }
    }

    public final class SendingDomains {
        public JsonNode list() {
            return request("GET", teamsPath("/sending_domains"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/sending_domains/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/sending_domains"), body, null);
        }

        public JsonNode update(String id, Object body) {
            return request("PATCH", "/api/v1/sending_domains/" + id(id), body, null);
        }

        public JsonNode refresh(String id) {
            return request("POST", "/api/v1/sending_domains/" + id(id) + "/refresh", null, null);
        }

        public JsonNode verify(String id) {
            return request("POST", "/api/v1/sending_domains/" + id(id) + "/verify", null, null);
        }

        public JsonNode suspend(String id) {
            return request("POST", "/api/v1/sending_domains/" + id(id) + "/suspend", null, null);
        }

        public JsonNode resume(String id) {
            return request("POST", "/api/v1/sending_domains/" + id(id) + "/resume", null, null);
        }

        public JsonNode makePrimary(String id) {
            return request("POST", "/api/v1/sending_domains/" + id(id) + "/make_primary", null, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/sending_domains/" + id(id), null, null);
        }

        public JsonNode flushQueue(String id) {
            return request("POST", "/api/v1/sending_domains/" + id(id) + "/flush_queue", null, null);
        }

        public JsonNode move(String id, Object body) {
            return request("POST", "/api/v1/sending_domains/" + id(id) + "/move", body, null);
        }

        public JsonNode canISendThis(String id) {
            return request("POST", "/api/v1/sending_domains/" + id(id) + "/can_i_send_this", null, null);
        }

        public JsonNode canISendThisResult(String id, String token) {
            Map<String, Object> query = new LinkedHashMap<>();
            query.put("token", required(token, "token"));
            return request("GET", "/api/v1/sending_domains/" + id(id) + "/can_i_send_this" + query(query), null, null);
        }
    }

    public final class Tenants {
        public JsonNode list() {
            return request("GET", teamsPath("/tenants"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/tenants/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/tenants"), body, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/tenants/" + id(id), null, null);
        }

        public JsonNode update(String id, Object body) {
            return request("PATCH", "/api/v1/tenants/" + id(id), body, null);
        }

        public JsonNode suspend(String id) {
            return request("POST", "/api/v1/tenants/" + id(id) + "/suspend", null, null);
        }

        public JsonNode resume(String id) {
            return request("POST", "/api/v1/tenants/" + id(id) + "/resume", null, null);
        }
    }

    public final class Inboxes {
        public JsonNode list() {
            return request("GET", teamsPath("/inboxes"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/inboxes/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/inboxes"), body, null);
        }

        public JsonNode verify(String id) {
            return request("POST", "/api/v1/inboxes/" + id(id) + "/verify", null, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/inboxes/" + id(id), null, null);
        }

        public JsonNode update(String id, Object body) {
            return request("PATCH", "/api/v1/inboxes/" + id(id), body, null);
        }
    }

    public final class Messages {
        public JsonNode list(String inboxId) {
            return request("GET", "/api/v1/inboxes/" + id(inboxId) + "/inbound_messages", null, null);
        }

        public JsonNode get(String inboxId, String id) {
            return request("GET", "/api/v1/inboxes/" + id(inboxId) + "/inbound_messages/" + id(id), null, null);
        }

        public byte[] downloadAttachment(String inboxId, String id, int index) {
            return requestRaw(
                    "GET",
                    "/api/v1/inboxes/" + id(inboxId) + "/inbound_messages/" + id(id) + "/attachments/" + index,
                    null,
                    null
            );
        }
    }

    public final class Events {
        public JsonNode listTeam() {
            return request("GET", teamsPath("/message_events"), null, null);
        }

        public JsonNode list(String clusterId) {
            return request("GET", teamsPath("/clusters/" + id(clusterId) + "/message_events"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/message_events/" + id(id), null, null);
        }
    }

    public final class SmtpCredentials {
        public JsonNode create(String clusterId, Object body) {
            return request("POST", teamsPath("/clusters/" + id(clusterId) + "/smtp_credentials"), body, null);
        }

        public JsonNode delete(String clusterId, String id) {
            return request("DELETE", teamsPath("/clusters/" + id(clusterId) + "/smtp_credentials/" + id(id)), null, null);
        }

        public JsonNode enable(String clusterId, String id) {
            return request("POST", teamsPath("/clusters/" + id(clusterId) + "/smtp_credentials/" + id(id) + "/enable"), null, null);
        }
    }

    public final class Webhooks {
        public JsonNode list() {
            return request("GET", teamsPath("/webhook_endpoints"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/webhook_endpoints/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/webhook_endpoints"), body, null);
        }

        public JsonNode update(String id, Object body) {
            return request("PATCH", "/api/v1/webhook_endpoints/" + id(id), body, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/webhook_endpoints/" + id(id), null, null);
        }

        public JsonNode sendTest(String id) {
            return request("POST", "/api/v1/webhook_endpoints/" + id(id) + "/send_test", null, null);
        }

        public boolean verify(String secret, String timestamp, String rawBody, String signature) {
            String provided = signature == null ? "" : signature;
            if (provided.startsWith("sha256=")) {
                provided = provided.substring("sha256=".length());
            }
            byte[] expected = hmacSha256(secret, timestamp + "." + rawBody);
            byte[] given;
            try {
                given = HexFormat.of().parseHex(provided);
            } catch (IllegalArgumentException e) {
                return false;
            }
            return MessageDigest.isEqual(expected, given);
        }
    }

    public final class Templates {
        public JsonNode list() {
            return request("GET", teamsPath("/templates"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/templates/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/templates"), body, null);
        }

        public JsonNode update(String id, Object body) {
            return request("PATCH", "/api/v1/templates/" + id(id), body, null);
        }

        public JsonNode publish(String id) {
            return request("POST", "/api/v1/templates/" + id(id) + "/publish", null, null);
        }

        public JsonNode duplicate(String id) {
            return request("POST", "/api/v1/templates/" + id(id) + "/duplicate", null, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/templates/" + id(id), null, null);
        }
    }

    public final class Suppressions {
        public JsonNode list() {
            return request("GET", teamsPath("/suppressions"), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/suppressions"), body, null);
        }

        public JsonNode import_(Object body) {
            return request("POST", teamsPath("/suppressions/import"), body, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/suppressions/" + id(id), null, null);
        }

        public JsonNode bulkDelete(Object body) {
            return request("POST", teamsPath("/suppressions/bulk_delete"), body, null);
        }
    }

    public final class Firewall {
        public JsonNode get() {
            return request("GET", teamsPath("/firewall"), null, null);
        }

        public JsonNode update(Object body) {
            return request("PATCH", teamsPath("/firewall"), body, null);
        }

        public JsonNode addEntry(Object body) {
            return request("POST", teamsPath("/firewall_entries"), body, null);
        }

        public JsonNode deleteEntry(String id) {
            return request("DELETE", "/api/v1/firewall_entries/" + id(id), null, null);
        }
    }

    public final class OutboundMessages {
        public JsonNode list() {
            return list(null);
        }

        public JsonNode list(OutboundMessageListOptions options) {
            Map<String, Object> query = new LinkedHashMap<>();
            if (options != null) {
                query.put("q", options.q);
                query.put("before", options.before);
                query.put("limit", options.limit);
            }
            return request("GET", teamsPath("/outbound_messages") + query(query), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/outbound_messages/" + id(id), null, null);
        }

        public String raw(String id) {
            byte[] raw = requestRaw("GET", "/api/v1/outbound_messages/" + id(id) + "/raw", null, null);
            return new String(raw, StandardCharsets.UTF_8);
        }

        public byte[] downloadAttachment(String id, int index) {
            return requestRaw("GET", "/api/v1/outbound_messages/" + id(id) + "/attachments/" + index, null, null);
        }
    }

    public final class OutboundRetention {
        public JsonNode get() {
            return request("GET", teamsPath("/outbound_retention"), null, null);
        }

        public JsonNode update(Object body) {
            return request("PATCH", teamsPath("/outbound_retention"), body, null);
        }
    }

    public final class DkimSigning {
        public JsonNode get() {
            return request("GET", teamsPath("/dkim_signing"), null, null);
        }

        public JsonNode update(Object body) {
            return request("PATCH", teamsPath("/dkim_signing"), body, null);
        }
    }

    public final class Recipients {
        public JsonNode get(String email) {
            Map<String, Object> query = new LinkedHashMap<>();
            query.put("email", required(email, "email"));
            return request("GET", teamsPath("/recipients") + query(query), null, null);
        }
    }

    public final class Analytics {
        public JsonNode get() {
            return get(null);
        }

        public JsonNode get(AnalyticsOptions options) {
            Map<String, Object> query = new LinkedHashMap<>();
            if (options != null) {
                query.put("since", options.since);
                query.put("until", options.until);
                query.put("dimension", options.dimension);
                query.put("min_processed", options.minProcessed);
                query.put("compare", options.compare);
                query.put("compare_since", options.compareSince);
                query.put("compare_until", options.compareUntil);
            }
            return request("GET", teamsPath("/analytics") + query(query), null, null);
        }
    }

    public final class Status {
        public JsonNode get() {
            return request("GET", teamsPath("/status"), null, null);
        }
    }

    public final class PlannedSends {
        public JsonNode list() {
            return request("GET", teamsPath("/planned_sends"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/planned_sends/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/planned_sends"), body, null);
        }

        public JsonNode cancel(String id) {
            return request("DELETE", "/api/v1/planned_sends/" + id(id), null, null);
        }
    }

    public final class SupportTickets {
        public JsonNode list() {
            return list(null);
        }

        public JsonNode list(SupportTicketListOptions options) {
            Map<String, Object> query = new LinkedHashMap<>();
            if (options != null) {
                query.put("all", options.all);
            }
            return request("GET", teamsPath("/support_tickets") + query(query), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/support_tickets/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/support_tickets"), body, null);
        }

        public JsonNode reply(String id, Object body) {
            return request("POST", "/api/v1/support_tickets/" + id(id) + "/reply", body, null);
        }
    }

    public final class ShieldSites {
        public JsonNode list() {
            return request("GET", teamsPath("/shield_sites"), null, null);
        }

        public JsonNode get(String id) {
            return request("GET", "/api/v1/shield_sites/" + id(id), null, null);
        }

        public JsonNode create(Object body) {
            return request("POST", teamsPath("/shield_sites"), body, null);
        }

        public JsonNode update(String id, Object body) {
            return request("PATCH", "/api/v1/shield_sites/" + id(id), body, null);
        }

        public JsonNode rotateSecret(String id) {
            return request("POST", "/api/v1/shield_sites/" + id(id) + "/rotate_secret", null, null);
        }

        public JsonNode delete(String id) {
            return request("DELETE", "/api/v1/shield_sites/" + id(id), null, null);
        }
    }

    private static String query(Map<String, Object> params) {
        StringBuilder out = new StringBuilder();
        for (Map.Entry<String, Object> entry : params.entrySet()) {
            if (entry.getValue() == null) {
                continue;
            }
            out.append(out.length() == 0 ? '?' : '&')
                    .append(URLEncoder.encode(entry.getKey(), StandardCharsets.UTF_8))
                    .append('=')
                    .append(URLEncoder.encode(String.valueOf(entry.getValue()), StandardCharsets.UTF_8));
        }
        return out.toString();
    }

    private static String required(String value, String name) {
        if (value == null || value.isEmpty()) {
            throw new IllegalArgumentException(name + " is required");
        }
        return value;
    }

    private String teamsPath(String suffix) {
        if (teamId == null || teamId.isEmpty()) {
            throw new IllegalStateException("team id is required");
        }
        return "/api/v1/teams/" + teamId + suffix;
    }

    private JsonNode request(String method, String path, Object body, Map<String, String> headers) {
        byte[] raw = requestRaw(method, path, body, headers);
        if (raw.length == 0) {
            return MAPPER.createObjectNode();
        }
        try {
            return MAPPER.readTree(raw);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    private byte[] requestRaw(String method, String path, Object body, Map<String, String> headers) {
        HttpRequest.Builder builder = HttpRequest.newBuilder(URI.create(baseUrl + path))
                .timeout(Duration.ofSeconds(30))
                .header("Authorization", "Bearer " + apiKey);
        if (body != null) {
            builder.header("Content-Type", "application/json");
            builder.method(method, HttpRequest.BodyPublishers.ofString(toJson(body), StandardCharsets.UTF_8));
        } else if ("GET".equals(method)) {
            builder.GET();
        } else if ("DELETE".equals(method)) {
            builder.DELETE();
        } else {
            builder.method(method, HttpRequest.BodyPublishers.noBody());
        }
        if (headers != null) {
            headers.forEach(builder::header);
        }
        HttpResponse<byte[]> response;
        try {
            response = httpClient.send(builder.build(), HttpResponse.BodyHandlers.ofByteArray());
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(e);
        }
        byte[] raw = response.body() == null ? new byte[0] : response.body();
        int status = response.statusCode();
        if (status < 200 || status >= 300) {
            throw parseError(raw);
        }
        return raw;
    }

    private static ApiError parseError(byte[] raw) {
        try {
            JsonNode node = MAPPER.readTree(raw);
            return new ApiError(text(node, "error"), text(node, "field"), text(node, "message"));
        } catch (Exception e) {
            return new ApiError("http_error", null, new String(raw, StandardCharsets.UTF_8));
        }
    }

    private static String text(JsonNode node, String field) {
        JsonNode value = node.get(field);
        return value == null || value.isNull() ? null : value.asText();
    }

    private static String toJson(Object body) {
        try {
            return MAPPER.writeValueAsString(body);
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    private static Object withSandbox(Object body) {
        JsonNode node = MAPPER.valueToTree(body);
        if (node instanceof ObjectNode objectNode) {
            ObjectNode copy = objectNode.deepCopy();
            copy.put("sandbox", true);
            return copy;
        }
        throw new IllegalArgumentException("sendOnCluster body must be a JSON object");
    }

    private static byte[] hmacSha256(String secret, String payload) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            return mac.doFinal(payload.getBytes(StandardCharsets.UTF_8));
        } catch (NoSuchAlgorithmException | InvalidKeyException e) {
            throw new IllegalStateException(e);
        }
    }

    private static String id(String value) {
        return value;
    }

    private static String trimTrailingSlash(String url) {
        if (url.endsWith("/")) {
            return url.substring(0, url.length() - 1);
        }
        return url;
    }
}
