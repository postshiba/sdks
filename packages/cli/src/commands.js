// @ts-check

/**
 * @typedef {object} CommandRow
 * @property {string} resource
 * @property {string} action
 * @property {string} method
 * @property {string} path
 * @property {boolean} team
 * @property {string[]} ids
 * @property {boolean} data
 * @property {boolean} destructive
 * @property {boolean} binary
 * @property {string[]} [columns]
 * @property {string[]} query API query parameter names this action accepts
 * @property {string[]} required query parameters that must be set
 * @property {boolean} cluster sends X-Capsule-Cluster-Id when a cluster id is set
 */

/**
 * Query parameters that are flags without a value. Passing the flag sends `true`.
 */
export const BOOLEAN_QUERY = new Set(["compare", "all"]);

/**
 * @param {string} resource
 * @param {string} action
 * @param {string} method
 * @param {string} path
 * @param {{ data?: boolean, binary?: boolean, columns?: string[], query?: string[], required?: string[], cluster?: boolean }} [extra]
 * @returns {CommandRow}
 */
function row(resource, action, method, path, extra = {}) {
  return {
    resource,
    action,
    method,
    path,
    team: path.includes(":teamId"),
    ids: pathParamNames(path),
    data: extra.data ?? false,
    destructive: isDestructive(action),
    binary: extra.binary ?? false,
    columns: extra.columns,
    query: extra.query ?? [],
    required: extra.required ?? [],
    cluster: extra.cluster ?? false,
  };
}

/**
 * Actions that remove, stop, or discard something ask before they run.
 * `cancel` is exact so `cancel-boost` keeps running without a confirm.
 * @param {string} action
 */
export function isDestructive(action) {
  return (
    /^(delete|suspend|release|unassign)/.test(action) ||
    /^(cancel|rotate-secret|flush-queue|remove-ip|detach|bulk-delete)$/.test(action)
  );
}

/**
 * The CLI flag for a query parameter: `min_processed` is `--min-processed`.
 * @param {string} name
 */
export function queryFlag(name) {
  return name.replace(/_/g, "-");
}

/** @type {CommandRow[]} */
export const commands = [
  row("clusters", "list", "GET", "/api/v1/teams/:teamId/clusters", {
    columns: ["id", "name", "status", "plan", "sending_ready"],
  }),
  row("clusters", "get", "GET", "/api/v1/clusters/:id"),
  row("clusters", "create", "POST", "/api/v1/teams/:teamId/clusters", { data: true }),
  row("clusters", "update", "PATCH", "/api/v1/clusters/:id", { data: true }),
  row("clusters", "suspend", "POST", "/api/v1/clusters/:id/suspend"),
  row("clusters", "resume", "POST", "/api/v1/clusters/:id/resume"),
  row("clusters", "delete", "DELETE", "/api/v1/clusters/:id"),
  row("clusters", "boost", "POST", "/api/v1/clusters/:id/boost", { data: true }),
  row("clusters", "extend-boost", "POST", "/api/v1/clusters/:id/extend_boost", { data: true }),
  row("clusters", "cancel-boost", "POST", "/api/v1/clusters/:id/cancel_boost"),
  row("clusters", "reactivate", "POST", "/api/v1/clusters/:id/reactivate"),
  row("clusters", "set-auto-boost", "PATCH", "/api/v1/clusters/:id/auto_boost", { data: true }),
  row("emails", "send-bulk", "POST", "/api/v1/emails/bulk", { data: true, cluster: true }),
  row("emails", "list-bulk", "GET", "/api/v1/emails/bulk", {
    query: ["reference"],
    columns: ["id", "reference", "status", "total_messages", "released_count", "failed_count"],
  }),
  row("emails", "get-bulk", "GET", "/api/v1/emails/bulk/:id"),
  row("network", "list", "GET", "/api/v1/teams/:teamId/network", {
    columns: ["id", "address", "status", "kind", "classification"],
  }),
  row("network", "create", "POST", "/api/v1/teams/:teamId/network", { data: true }),
  row("network", "assign", "POST", "/api/v1/teams/:teamId/network/assign", { data: true }),
  row("network", "unassign", "POST", "/api/v1/teams/:teamId/network/unassign", { data: true }),
  row("network", "switch", "POST", "/api/v1/teams/:teamId/network/switch", { data: true }),
  row("network", "release", "POST", "/api/v1/teams/:teamId/network/release", { data: true }),
  row("network", "warmup", "POST", "/api/v1/teams/:teamId/network/warmup", { data: true }),
  row("ip-pools", "list", "GET", "/api/v1/teams/:teamId/ip_pools", {
    query: ["classification"],
    columns: ["id", "name", "classification", "warmup_overflow", "created_at"],
  }),
  row("ip-pools", "get", "GET", "/api/v1/ip_pools/:id"),
  row("ip-pools", "create", "POST", "/api/v1/teams/:teamId/ip_pools", { data: true }),
  row("ip-pools", "update", "PATCH", "/api/v1/ip_pools/:id", { data: true }),
  row("ip-pools", "delete", "DELETE", "/api/v1/ip_pools/:id"),
  row("ip-pools", "add-ip", "POST", "/api/v1/ip_pools/:id/add_ip", { data: true }),
  row("ip-pools", "remove-ip", "POST", "/api/v1/ip_pools/:id/remove_ip", { data: true }),
  row("ip-pools", "attach", "POST", "/api/v1/ip_pools/:id/attach", { data: true }),
  row("ip-pools", "detach", "POST", "/api/v1/ip_pools/:id/detach", { data: true }),
  row("sending-domains", "list", "GET", "/api/v1/teams/:teamId/sending_domains", {
    columns: ["id", "name", "dkim_status", "return_path_status", "primary"],
  }),
  row("sending-domains", "get", "GET", "/api/v1/sending_domains/:id"),
  row("sending-domains", "create", "POST", "/api/v1/teams/:teamId/sending_domains", { data: true }),
  row("sending-domains", "update", "PATCH", "/api/v1/sending_domains/:id", { data: true }),
  row("sending-domains", "refresh", "POST", "/api/v1/sending_domains/:id/refresh"),
  row("sending-domains", "verify", "POST", "/api/v1/sending_domains/:id/verify"),
  row("sending-domains", "suspend", "POST", "/api/v1/sending_domains/:id/suspend"),
  row("sending-domains", "resume", "POST", "/api/v1/sending_domains/:id/resume"),
  row("sending-domains", "make-primary", "POST", "/api/v1/sending_domains/:id/make_primary"),
  row("sending-domains", "delete", "DELETE", "/api/v1/sending_domains/:id"),
  row("sending-domains", "flush-queue", "POST", "/api/v1/sending_domains/:id/flush_queue"),
  row("sending-domains", "move", "POST", "/api/v1/sending_domains/:id/move", { data: true }),
  row("sending-domains", "can-i-send-this", "POST", "/api/v1/sending_domains/:id/can_i_send_this"),
  row("sending-domains", "can-i-send-this-result", "GET", "/api/v1/sending_domains/:id/can_i_send_this", {
    query: ["token"],
    required: ["token"],
  }),
  row("tenants", "list", "GET", "/api/v1/teams/:teamId/tenants", {
    columns: ["id", "name", "slug", "suspended"],
  }),
  row("tenants", "get", "GET", "/api/v1/tenants/:id"),
  row("tenants", "create", "POST", "/api/v1/teams/:teamId/tenants", { data: true }),
  row("tenants", "update", "PATCH", "/api/v1/tenants/:id", { data: true }),
  row("tenants", "suspend", "POST", "/api/v1/tenants/:id/suspend"),
  row("tenants", "resume", "POST", "/api/v1/tenants/:id/resume"),
  row("tenants", "delete", "DELETE", "/api/v1/tenants/:id"),
  row("inboxes", "list", "GET", "/api/v1/teams/:teamId/inboxes", {
    columns: ["id", "name", "address", "mx_status"],
  }),
  row("inboxes", "get", "GET", "/api/v1/inboxes/:id"),
  row("inboxes", "create", "POST", "/api/v1/teams/:teamId/inboxes", { data: true }),
  row("inboxes", "update", "PATCH", "/api/v1/inboxes/:id", { data: true }),
  row("inboxes", "verify", "POST", "/api/v1/inboxes/:id/verify"),
  row("inboxes", "delete", "DELETE", "/api/v1/inboxes/:id"),
  row("messages", "list", "GET", "/api/v1/inboxes/:inboxId/inbound_messages", {
    columns: ["id", "from", "subject", "drain_status"],
  }),
  row("messages", "get", "GET", "/api/v1/inboxes/:inboxId/inbound_messages/:id"),
  row("messages", "update", "PATCH", "/api/v1/inboxes/:inboxId/inbound_messages/:id", { data: true }),
  row("messages", "download-attachment", "GET", "/api/v1/inboxes/:inboxId/inbound_messages/:id/attachments/:index", {
    binary: true,
  }),
  row("events", "list-team", "GET", "/api/v1/teams/:teamId/message_events", {
    columns: ["id", "event_type", "recipient", "occurred_at"],
  }),
  row("events", "list", "GET", "/api/v1/teams/:teamId/clusters/:clusterId/message_events", {
    columns: ["id", "event_type", "recipient", "occurred_at"],
  }),
  row("events", "get", "GET", "/api/v1/message_events/:id"),
  row("outbound-messages", "list", "GET", "/api/v1/teams/:teamId/outbound_messages", {
    query: ["q", "before", "limit"],
    columns: ["id", "from", "to", "subject", "created_at"],
  }),
  row("outbound-messages", "get", "GET", "/api/v1/outbound_messages/:id"),
  row("outbound-messages", "raw", "GET", "/api/v1/outbound_messages/:id/raw", { binary: true }),
  row("outbound-messages", "download-attachment", "GET", "/api/v1/outbound_messages/:id/attachments/:index", {
    binary: true,
  }),
  row("outbound-retention", "get", "GET", "/api/v1/teams/:teamId/outbound_retention"),
  row("outbound-retention", "update", "PATCH", "/api/v1/teams/:teamId/outbound_retention", { data: true }),
  row("dkim-signing", "get", "GET", "/api/v1/teams/:teamId/dkim_signing"),
  row("dkim-signing", "update", "PATCH", "/api/v1/teams/:teamId/dkim_signing", { data: true }),
  row("recipients", "get", "GET", "/api/v1/teams/:teamId/recipients", { query: ["email"], required: ["email"] }),
  row("analytics", "get", "GET", "/api/v1/teams/:teamId/analytics", {
    query: ["since", "until", "dimension", "min_processed", "compare", "compare_since", "compare_until"],
  }),
  row("status", "get", "GET", "/api/v1/teams/:teamId/status"),
  row("planned-sends", "list", "GET", "/api/v1/teams/:teamId/planned_sends", {
    columns: ["id", "name", "cluster_id", "volume_per_hour", "scheduled_for", "status"],
  }),
  row("planned-sends", "get", "GET", "/api/v1/planned_sends/:id"),
  row("planned-sends", "create", "POST", "/api/v1/teams/:teamId/planned_sends", { data: true }),
  row("planned-sends", "cancel", "DELETE", "/api/v1/planned_sends/:id"),
  row("support-tickets", "list", "GET", "/api/v1/teams/:teamId/support_tickets", {
    query: ["all"],
    columns: ["id", "subject", "category", "status", "updated_at"],
  }),
  row("support-tickets", "get", "GET", "/api/v1/support_tickets/:id"),
  row("support-tickets", "create", "POST", "/api/v1/teams/:teamId/support_tickets", { data: true }),
  row("support-tickets", "reply", "POST", "/api/v1/support_tickets/:id/reply", { data: true }),
  row("smtp-credentials", "create", "POST", "/api/v1/teams/:teamId/clusters/:clusterId/smtp_credentials", {
    data: true,
  }),
  row("smtp-credentials", "delete", "DELETE", "/api/v1/teams/:teamId/clusters/:clusterId/smtp_credentials/:id"),
  row("smtp-credentials", "enable", "POST", "/api/v1/teams/:teamId/clusters/:clusterId/smtp_credentials/:id/enable"),
  row("webhooks", "list", "GET", "/api/v1/teams/:teamId/webhook_endpoints", {
    columns: ["id", "url", "enabled"],
  }),
  row("webhooks", "get", "GET", "/api/v1/webhook_endpoints/:id"),
  row("webhooks", "create", "POST", "/api/v1/teams/:teamId/webhook_endpoints", { data: true }),
  row("webhooks", "update", "PATCH", "/api/v1/webhook_endpoints/:id", { data: true }),
  row("webhooks", "delete", "DELETE", "/api/v1/webhook_endpoints/:id"),
  row("webhooks", "send-test", "POST", "/api/v1/webhook_endpoints/:id/send_test"),
  row("templates", "list", "GET", "/api/v1/teams/:teamId/templates", {
    columns: ["id", "name", "alias", "published"],
  }),
  row("templates", "get", "GET", "/api/v1/templates/:id"),
  row("templates", "create", "POST", "/api/v1/teams/:teamId/templates", { data: true }),
  row("templates", "update", "PATCH", "/api/v1/templates/:id", { data: true }),
  row("templates", "publish", "POST", "/api/v1/templates/:id/publish"),
  row("templates", "duplicate", "POST", "/api/v1/templates/:id/duplicate"),
  row("templates", "delete", "DELETE", "/api/v1/templates/:id"),
  row("suppressions", "list", "GET", "/api/v1/teams/:teamId/suppressions", {
    columns: ["id", "email", "reason", "tenant"],
  }),
  row("suppressions", "create", "POST", "/api/v1/teams/:teamId/suppressions", { data: true }),
  row("suppressions", "import", "POST", "/api/v1/teams/:teamId/suppressions/import", { data: true }),
  row("suppressions", "delete", "DELETE", "/api/v1/suppressions/:id"),
  row("suppressions", "bulk-delete", "POST", "/api/v1/teams/:teamId/suppressions/bulk_delete", { data: true }),
  row("firewall", "get", "GET", "/api/v1/teams/:teamId/firewall"),
  row("firewall", "update", "PATCH", "/api/v1/teams/:teamId/firewall", { data: true }),
  row("firewall", "add-entry", "POST", "/api/v1/teams/:teamId/firewall_entries", { data: true }),
  row("firewall", "delete-entry", "DELETE", "/api/v1/firewall_entries/:id"),
  row("shield-sites", "list", "GET", "/api/v1/teams/:teamId/shield_sites", {
    columns: ["id", "name", "public_key", "allowed_hostnames", "created_at"],
  }),
  row("shield-sites", "get", "GET", "/api/v1/shield_sites/:id"),
  row("shield-sites", "create", "POST", "/api/v1/teams/:teamId/shield_sites", { data: true }),
  row("shield-sites", "update", "PATCH", "/api/v1/shield_sites/:id", { data: true }),
  row("shield-sites", "rotate-secret", "POST", "/api/v1/shield_sites/:id/rotate_secret"),
  row("shield-sites", "delete", "DELETE", "/api/v1/shield_sites/:id"),
];

/**
 * @param {string} name
 */
export function kebab(name) {
  return name.replace(/[A-Z]/g, (ch) => `-${ch.toLowerCase()}`);
}

/**
 * @param {string} resource
 * @param {string} action
 */
export function findCommand(resource, action) {
  return commands.find((item) => item.resource === resource && item.action === action);
}

export function resources() {
  return [...new Set(commands.map((item) => item.resource))];
}

/**
 * @param {string} resource
 */
export function actionsFor(resource) {
  return commands.filter((item) => item.resource === resource);
}

/**
 * @param {string} path
 */
export function pathParamNames(path) {
  return [...path.matchAll(/:([A-Za-z]+)/g)].map((match) => match[1]).filter((name) => name !== "teamId");
}

/**
 * @param {string} path
 * @param {Record<string, string | undefined>} params
 */
export function interpolatePath(path, params) {
  return path.replace(/:([A-Za-z]+)/g, (_, name) => {
    const value = params[name];
    if (value === undefined || value === null || value === "") {
      throw new Error(`missing path param :${name}`);
    }
    const text = String(value);
    return /[^A-Za-z0-9._~-]/.test(text) ? encodeURIComponent(text) : text;
  });
}

/**
 * @param {CommandRow} item
 */
export function actionUsage(item) {
  const ids = item.ids.map((name) => `<${name}>`);
  const parts = [item.action, ...ids];
  for (const name of item.query) {
    const flag = `--${queryFlag(name)}`;
    const text = BOOLEAN_QUERY.has(name) ? flag : `${flag} VALUE`;
    parts.push(item.required.includes(name) ? text : `[${text}]`);
  }
  if (item.data) parts.push("--data");
  if (item.binary) parts.push("[--output PATH]");
  return parts.join(" ");
}
