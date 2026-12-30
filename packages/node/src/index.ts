import { createHmac, timingSafeEqual } from "node:crypto";

export type Id = string;
export type Json = Record<string, unknown>;
export type SendCalendar = { method: "REQUEST" | "CANCEL" | "REPLY"; content: string };
export type SendRequest = Json & { calendar?: SendCalendar };

export type PostShibaOptions = {
  baseUrl?: string;
  teamId?: Id;
};

export type SendOptions = {
  clusterId?: Id;
};

export type ClusterSendOptions = {
  idempotencyKey?: string;
  sandbox?: boolean;
};

export type QueryValue = string | number | boolean | null | undefined;
export type Query = Record<string, QueryValue>;

export type BulkListOptions = {
  reference?: string;
};

export type IpPoolListOptions = {
  classification?: string;
};

export type OutboundMessageListOptions = {
  q?: string;
  before?: string;
  limit?: number;
};

export type AnalyticsOptions = {
  since?: string;
  until?: string;
  dimension?: string;
  minProcessed?: number;
  compare?: boolean;
  compareSince?: string;
  compareUntil?: string;
};

export type SupportTicketListOptions = {
  all?: boolean;
};

export class PostShibaError extends Error {
  readonly error: string;
  readonly field: string | null;

  constructor(attrs: { error?: string; field?: string | null; message?: string }) {
    super(attrs.message ?? attrs.error ?? "Request failed");
    this.name = "PostShibaError";
    this.error = attrs.error ?? "error";
    this.field = attrs.field ?? null;
  }
}

function parseJson(text: string): unknown {
  if (!text) return {};
  try {
    return JSON.parse(text);
  } catch {
    return text;
  }
}

function queryString(query: Query | undefined): string {
  if (!query) return "";
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(query)) {
    if (value === undefined || value === null) continue;
    params.append(key, String(value));
  }
  const encoded = params.toString();
  return encoded ? `?${encoded}` : "";
}

function clusterHeaders(options: SendOptions): Record<string, string> {
  const headers: Record<string, string> = {};
  if (options.clusterId !== undefined && options.clusterId !== null && options.clusterId !== "") {
    headers["X-Capsule-Cluster-Id"] = String(options.clusterId);
  }
  return headers;
}

function asErrorPayload(value: unknown): { error?: string; field?: string; message?: string } {
  if (value && typeof value === "object") return value as { error?: string; field?: string; message?: string };
  return {};
}

export class PostShiba {
  readonly apiKey: string;
  readonly baseUrl: string;
  readonly teamId?: Id;

  constructor(apiKey: string, options: PostShibaOptions = {}) {
    this.apiKey = apiKey;
    this.baseUrl = (options.baseUrl ?? "https://app.postshiba.com").replace(/\/$/, "");
    this.teamId = options.teamId;
  }

  private requireTeamId(): Id {
    if (this.teamId === undefined || this.teamId === null || this.teamId === "") {
      throw new Error("teamId is required");
    }
    return this.teamId;
  }

  private async request(
    method: string,
    path: string,
    opts: {
      body?: unknown;
      headers?: Record<string, string>;
      binary?: boolean;
      text?: boolean;
      team?: boolean;
      query?: Query;
    } = {},
  ): Promise<unknown> {
    const base = opts.team ? `/api/v1/teams/${this.requireTeamId()}${path}` : path;
    const resolved = `${base}${queryString(opts.query)}`;
    const headers: Record<string, string> = {
      Authorization: `Bearer ${this.apiKey}`,
      Accept: "application/json",
      ...opts.headers,
    };
    if (opts.body !== undefined) headers["Content-Type"] = "application/json";

    const res = await fetch(`${this.baseUrl}${resolved}`, {
      method,
      headers,
      body: opts.body === undefined ? undefined : JSON.stringify(opts.body),
    });

    if (!res.ok) {
      const payload = asErrorPayload(parseJson(await res.text()));
      throw new PostShibaError({
        error: payload.error,
        field: payload.field ?? null,
        message: payload.message,
      });
    }

    if (opts.binary) return res.arrayBuffer();
    if (opts.text) return res.text();
    return parseJson(await res.text());
  }

  readonly users = {
    me: () => this.request("GET", "/api/v1/users/me"),
  };

  readonly emails = {
    send: (body: SendRequest, options: SendOptions = {}) =>
      this.request("POST", "/api/v1/emails", { body, headers: clusterHeaders(options) }),
    sendBulk: (body: Json, options: SendOptions = {}) =>
      this.request("POST", "/api/v1/emails/bulk", { body, headers: clusterHeaders(options) }),
    listBulk: (options: BulkListOptions = {}) => this.request("GET", "/api/v1/emails/bulk", { query: options }),
    getBulk: (id: Id) => this.request("GET", `/api/v1/emails/bulk/${id}`),
    sendOnCluster: (clusterId: Id, body: SendRequest, options: ClusterSendOptions = {}) => {
      const payload = options.sandbox ? { ...body, sandbox: true } : body;
      const headers: Record<string, string> = {};
      if (options.idempotencyKey) headers["Idempotency-Key"] = options.idempotencyKey;
      return this.request("POST", `/clusters/${clusterId}/sends`, { body: payload, headers, team: true });
    },
  };

  readonly clusters = {
    list: () => this.request("GET", "/clusters", { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/clusters/${id}`),
    create: (body: Json) => this.request("POST", "/clusters", { body, team: true }),
    update: (id: Id, body: Json) => this.request("PATCH", `/api/v1/clusters/${id}`, { body }),
    suspend: (id: Id) => this.request("POST", `/api/v1/clusters/${id}/suspend`),
    resume: (id: Id) => this.request("POST", `/api/v1/clusters/${id}/resume`),
    delete: (id: Id) => this.request("DELETE", `/api/v1/clusters/${id}`),
    boost: (id: Id, body: Json) => this.request("POST", `/api/v1/clusters/${id}/boost`, { body }),
    extendBoost: (id: Id, body: Json) => this.request("POST", `/api/v1/clusters/${id}/extend_boost`, { body }),
    cancelBoost: (id: Id) => this.request("POST", `/api/v1/clusters/${id}/cancel_boost`),
    reactivate: (id: Id) => this.request("POST", `/api/v1/clusters/${id}/reactivate`),
    setAutoBoost: (id: Id, body: Json) => this.request("PATCH", `/api/v1/clusters/${id}/auto_boost`, { body }),
  };

  readonly network = {
    list: () => this.request("GET", "/network", { team: true }),
    create: (body: Json) => this.request("POST", "/network", { body, team: true }),
    assign: (body: Json) => this.request("POST", "/network/assign", { body, team: true }),
    unassign: (body: Json) => this.request("POST", "/network/unassign", { body, team: true }),
    switch: (body: Json) => this.request("POST", "/network/switch", { body, team: true }),
    release: (body: Json) => this.request("POST", "/network/release", { body, team: true }),
    warmup: (body: Json) => this.request("POST", "/network/warmup", { body, team: true }),
  };

  readonly ipPools = {
    list: (options: IpPoolListOptions = {}) => this.request("GET", "/ip_pools", { team: true, query: options }),
    get: (id: Id) => this.request("GET", `/api/v1/ip_pools/${id}`),
    create: (body: Json) => this.request("POST", "/ip_pools", { body, team: true }),
    update: (id: Id, body: Json) => this.request("PATCH", `/api/v1/ip_pools/${id}`, { body }),
    delete: (id: Id) => this.request("DELETE", `/api/v1/ip_pools/${id}`),
    addIp: (id: Id, body: Json) => this.request("POST", `/api/v1/ip_pools/${id}/add_ip`, { body }),
    removeIp: (id: Id, body: Json) => this.request("POST", `/api/v1/ip_pools/${id}/remove_ip`, { body }),
    attach: (id: Id, body: Json) => this.request("POST", `/api/v1/ip_pools/${id}/attach`, { body }),
    detach: (id: Id, body: Json) => this.request("POST", `/api/v1/ip_pools/${id}/detach`, { body }),
  };

  readonly sendingDomains = {
    list: () => this.request("GET", "/sending_domains", { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/sending_domains/${id}`),
    create: (body: Json) => this.request("POST", "/sending_domains", { body, team: true }),
    update: (id: Id, body: Json) => this.request("PATCH", `/api/v1/sending_domains/${id}`, { body }),
    refresh: (id: Id) => this.request("POST", `/api/v1/sending_domains/${id}/refresh`),
    verify: (id: Id) => this.request("POST", `/api/v1/sending_domains/${id}/verify`),
    suspend: (id: Id) => this.request("POST", `/api/v1/sending_domains/${id}/suspend`),
    resume: (id: Id) => this.request("POST", `/api/v1/sending_domains/${id}/resume`),
    makePrimary: (id: Id) => this.request("POST", `/api/v1/sending_domains/${id}/make_primary`),
    delete: (id: Id) => this.request("DELETE", `/api/v1/sending_domains/${id}`),
    flushQueue: (id: Id) => this.request("POST", `/api/v1/sending_domains/${id}/flush_queue`),
    move: (id: Id, body: Json) => this.request("POST", `/api/v1/sending_domains/${id}/move`, { body }),
    canISendThis: (id: Id) => this.request("POST", `/api/v1/sending_domains/${id}/can_i_send_this`),
    canISendThisResult: (id: Id, token: string) => {
      if (!token) return Promise.reject(new Error("token is required"));
      return this.request("GET", `/api/v1/sending_domains/${id}/can_i_send_this`, { query: { token } });
    },
  };

  readonly tenants = {
    list: () => this.request("GET", "/tenants", { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/tenants/${id}`),
    create: (body: Json) => this.request("POST", "/tenants", { body, team: true }),
    update: (id: Id, body: Json) => this.request("PATCH", `/api/v1/tenants/${id}`, { body }),
    suspend: (id: Id) => this.request("POST", `/api/v1/tenants/${id}/suspend`),
    resume: (id: Id) => this.request("POST", `/api/v1/tenants/${id}/resume`),
    delete: (id: Id) => this.request("DELETE", `/api/v1/tenants/${id}`),
  };

  readonly inboxes = {
    list: () => this.request("GET", "/inboxes", { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/inboxes/${id}`),
    create: (body: Json) => this.request("POST", "/inboxes", { body, team: true }),
    update: (id: Id, body: Json) => this.request("PATCH", `/api/v1/inboxes/${id}`, { body }),
    verify: (id: Id) => this.request("POST", `/api/v1/inboxes/${id}/verify`),
    delete: (id: Id) => this.request("DELETE", `/api/v1/inboxes/${id}`),
  };

  readonly messages = {
    list: (inboxId: Id) => this.request("GET", `/api/v1/inboxes/${inboxId}/inbound_messages`),
    get: (inboxId: Id, id: Id) => this.request("GET", `/api/v1/inboxes/${inboxId}/inbound_messages/${id}`),
    downloadAttachment: (inboxId: Id, id: Id, index: number) =>
      this.request("GET", `/api/v1/inboxes/${inboxId}/inbound_messages/${id}/attachments/${index}`, { binary: true }),
  };

  readonly outboundMessages = {
    list: (options: OutboundMessageListOptions = {}) =>
      this.request("GET", "/outbound_messages", { team: true, query: options }),
    get: (id: Id) => this.request("GET", `/api/v1/outbound_messages/${id}`),
    raw: (id: Id) => this.request("GET", `/api/v1/outbound_messages/${id}/raw`, { text: true }) as Promise<string>,
    downloadAttachment: (id: Id, index: number) =>
      this.request("GET", `/api/v1/outbound_messages/${id}/attachments/${index}`, { binary: true }),
  };

  readonly outboundRetention = {
    get: () => this.request("GET", "/outbound_retention", { team: true }),
    update: (body: Json) => this.request("PATCH", "/outbound_retention", { body, team: true }),
  };

  readonly dkimSigning = {
    get: () => this.request("GET", "/dkim_signing", { team: true }),
    update: (body: Json) => this.request("PATCH", "/dkim_signing", { body, team: true }),
  };

  readonly recipients = {
    get: (email: string) => {
      if (!email) return Promise.reject(new Error("email is required"));
      return this.request("GET", "/recipients", { team: true, query: { email } });
    },
  };

  readonly analytics = {
    get: (options: AnalyticsOptions = {}) =>
      this.request("GET", "/analytics", {
        team: true,
        query: {
          since: options.since,
          until: options.until,
          dimension: options.dimension,
          min_processed: options.minProcessed,
          compare: options.compare,
          compare_since: options.compareSince,
          compare_until: options.compareUntil,
        },
      }),
  };

  readonly status = {
    get: () => this.request("GET", "/status", { team: true }),
  };

  readonly plannedSends = {
    list: () => this.request("GET", "/planned_sends", { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/planned_sends/${id}`),
    create: (body: Json) => this.request("POST", "/planned_sends", { body, team: true }),
    cancel: (id: Id) => this.request("DELETE", `/api/v1/planned_sends/${id}`),
  };

  readonly supportTickets = {
    list: (options: SupportTicketListOptions = {}) =>
      this.request("GET", "/support_tickets", { team: true, query: options }),
    get: (id: Id) => this.request("GET", `/api/v1/support_tickets/${id}`),
    create: (body: Json) => this.request("POST", "/support_tickets", { body, team: true }),
    reply: (id: Id, body: Json) => this.request("POST", `/api/v1/support_tickets/${id}/reply`, { body }),
  };

  readonly shieldSites = {
    list: () => this.request("GET", "/shield_sites", { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/shield_sites/${id}`),
    create: (body: Json) => this.request("POST", "/shield_sites", { body, team: true }),
    update: (id: Id, body: Json) => this.request("PATCH", `/api/v1/shield_sites/${id}`, { body }),
    rotateSecret: (id: Id) => this.request("POST", `/api/v1/shield_sites/${id}/rotate_secret`),
    delete: (id: Id) => this.request("DELETE", `/api/v1/shield_sites/${id}`),
  };

  readonly events = {
    listTeam: () => this.request("GET", "/message_events", { team: true }),
    list: (clusterId: Id) => this.request("GET", `/clusters/${clusterId}/message_events`, { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/message_events/${id}`),
  };

  readonly smtpCredentials = {
    create: (clusterId: Id, body: Json) =>
      this.request("POST", `/clusters/${clusterId}/smtp_credentials`, { body, team: true }),
    delete: (clusterId: Id, id: Id) =>
      this.request("DELETE", `/clusters/${clusterId}/smtp_credentials/${id}`, { team: true }),
    enable: (clusterId: Id, id: Id) =>
      this.request("POST", `/clusters/${clusterId}/smtp_credentials/${id}/enable`, { team: true }),
  };

  readonly webhooks = {
    list: () => this.request("GET", "/webhook_endpoints", { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/webhook_endpoints/${id}`),
    create: (body: Json) => this.request("POST", "/webhook_endpoints", { body, team: true }),
    update: (id: Id, body: Json) => this.request("PATCH", `/api/v1/webhook_endpoints/${id}`, { body }),
    delete: (id: Id) => this.request("DELETE", `/api/v1/webhook_endpoints/${id}`),
    sendTest: (id: Id) => this.request("POST", `/api/v1/webhook_endpoints/${id}/send_test`),
    verify: (rawBody: string, timestamp: string, signature: string, secret: string) =>
      verifySignature(rawBody, timestamp, signature, secret),
  };

  readonly templates = {
    list: () => this.request("GET", "/templates", { team: true }),
    get: (id: Id) => this.request("GET", `/api/v1/templates/${id}`),
    create: (body: Json) => this.request("POST", "/templates", { body, team: true }),
    update: (id: Id, body: Json) => this.request("PATCH", `/api/v1/templates/${id}`, { body }),
    publish: (id: Id) => this.request("POST", `/api/v1/templates/${id}/publish`),
    duplicate: (id: Id) => this.request("POST", `/api/v1/templates/${id}/duplicate`),
    delete: (id: Id) => this.request("DELETE", `/api/v1/templates/${id}`),
  };

  readonly suppressions = {
    list: () => this.request("GET", "/suppressions", { team: true }),
    create: (body: Json) => this.request("POST", "/suppressions", { body, team: true }),
    import: (body: Json) => this.request("POST", "/suppressions/import", { body, team: true }),
    bulkDelete: (body: Json) => this.request("POST", "/suppressions/bulk_delete", { body, team: true }),
    delete: (id: Id) => this.request("DELETE", `/api/v1/suppressions/${id}`),
  };

  readonly firewall = {
    get: () => this.request("GET", "/firewall", { team: true }),
    update: (body: Json) => this.request("PATCH", "/firewall", { body, team: true }),
    addEntry: (body: Json) => this.request("POST", "/firewall_entries", { body, team: true }),
    deleteEntry: (id: Id) => this.request("DELETE", `/api/v1/firewall_entries/${id}`),
  };
}

function verifySignature(rawBody: string, timestamp: string, signature: string, secret: string): boolean {
  const given = signature.replace(/^sha256=/, "");
  const expected = createHmac("sha256", secret).update(`${timestamp}.${rawBody}`).digest("hex");
  const a = Buffer.from(expected);
  const b = Buffer.from(given);
  if (a.length !== b.length) return false;
  return timingSafeEqual(a, b);
}
