using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace PostShiba;

public sealed class Client : IDisposable
{
    public const string DefaultBaseUrl = "https://app.postshiba.com";

    static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNamingPolicy = null
    };

    readonly string _apiKey;
    readonly string _baseUrl;
    readonly string? _teamId;
    readonly HttpClient _http;
    readonly bool _ownsHttp;

    public Client(string apiKey, string? baseUrl = null, string? teamId = null, HttpClient? httpClient = null)
    {
        ArgumentException.ThrowIfNullOrEmpty(apiKey);
        _apiKey = apiKey;
        _baseUrl = (baseUrl ?? DefaultBaseUrl).TrimEnd('/');
        _teamId = teamId;
        _ownsHttp = httpClient is null;
        _http = httpClient ?? new HttpClient();
        Users = new UsersResource(this);
        Emails = new EmailsResource(this);
        Clusters = new ClustersResource(this);
        Network = new NetworkResource(this);
        SendingDomains = new SendingDomainsResource(this);
        Tenants = new TenantsResource(this);
        Inboxes = new InboxesResource(this);
        Messages = new MessagesResource(this);
        Events = new EventsResource(this);
        SmtpCredentials = new SmtpCredentialsResource(this);
        Webhooks = new WebhooksResource(this);
        Suppressions = new SuppressionsResource(this);
        Templates = new TemplatesResource(this);
        Firewall = new FirewallResource(this);
        IpPools = new IpPoolsResource(this);
        OutboundMessages = new OutboundMessagesResource(this);
        OutboundRetention = new OutboundRetentionResource(this);
        DkimSigning = new DkimSigningResource(this);
        Recipients = new RecipientsResource(this);
        Analytics = new AnalyticsResource(this);
        Status = new StatusResource(this);
        PlannedSends = new PlannedSendsResource(this);
        SupportTickets = new SupportTicketsResource(this);
        ShieldSites = new ShieldSitesResource(this);
    }

    public UsersResource Users { get; }
    public EmailsResource Emails { get; }
    public ClustersResource Clusters { get; }
    public NetworkResource Network { get; }
    public SendingDomainsResource SendingDomains { get; }
    public TenantsResource Tenants { get; }
    public InboxesResource Inboxes { get; }
    public MessagesResource Messages { get; }
    public EventsResource Events { get; }
    public SmtpCredentialsResource SmtpCredentials { get; }
    public WebhooksResource Webhooks { get; }
    public SuppressionsResource Suppressions { get; }
    public TemplatesResource Templates { get; }
    public FirewallResource Firewall { get; }
    public IpPoolsResource IpPools { get; }
    public OutboundMessagesResource OutboundMessages { get; }
    public OutboundRetentionResource OutboundRetention { get; }
    public DkimSigningResource DkimSigning { get; }
    public RecipientsResource Recipients { get; }
    public AnalyticsResource Analytics { get; }
    public StatusResource Status { get; }
    public PlannedSendsResource PlannedSends { get; }
    public SupportTicketsResource SupportTickets { get; }
    public ShieldSitesResource ShieldSites { get; }

    internal string Team(string suffix)
    {
        if (string.IsNullOrEmpty(_teamId))
            throw new InvalidOperationException("teamId is required");
        return $"/api/v1/teams/{_teamId}{suffix}";
    }

    internal static string WithQuery(string path, params (string Key, object? Value)[] parameters)
    {
        var parts = new List<string>();
        foreach (var (key, value) in parameters)
        {
            if (value is null)
                continue;
            var text = value switch
            {
                bool b => b ? "true" : "false",
                IFormattable f => f.ToString(null, System.Globalization.CultureInfo.InvariantCulture),
                _ => value.ToString() ?? ""
            };
            parts.Add($"{Uri.EscapeDataString(key)}={Uri.EscapeDataString(text)}");
        }
        return parts.Count == 0 ? path : $"{path}?{string.Join("&", parts)}";
    }

    internal async Task<JsonElement> SendAsync(
        HttpMethod method,
        string path,
        object? body = null,
        bool sandbox = false,
        string? idempotencyKey = null,
        string? clusterId = null,
        CancellationToken cancellationToken = default)
    {
        var text = await SendRawAsync(method, path, body, sandbox, idempotencyKey, clusterId, cancellationToken);
        if (string.IsNullOrWhiteSpace(text))
            text = "{}";
        using var doc = JsonDocument.Parse(text);
        return doc.RootElement.Clone();
    }

    internal async Task<byte[]> SendBytesAsync(
        HttpMethod method,
        string path,
        CancellationToken cancellationToken = default)
    {
        using var request = BuildRequest(method, path, body: null, sandbox: false, idempotencyKey: null, clusterId: null);
        using var response = await _http.SendAsync(request, cancellationToken);
        var bytes = await response.Content.ReadAsByteArrayAsync(cancellationToken);
        if (!response.IsSuccessStatusCode)
            throw ToApiException(Encoding.UTF8.GetString(bytes));
        return bytes;
    }

    internal Task<string> SendTextAsync(
        HttpMethod method,
        string path,
        CancellationToken cancellationToken = default) =>
        SendRawAsync(method, path, body: null, sandbox: false, idempotencyKey: null, clusterId: null, cancellationToken);

    async Task<string> SendRawAsync(
        HttpMethod method,
        string path,
        object? body,
        bool sandbox,
        string? idempotencyKey,
        string? clusterId,
        CancellationToken cancellationToken)
    {
        using var request = BuildRequest(method, path, body, sandbox, idempotencyKey, clusterId);
        using var response = await _http.SendAsync(request, cancellationToken);
        var text = await response.Content.ReadAsStringAsync(cancellationToken);
        if (!response.IsSuccessStatusCode)
            throw ToApiException(text);
        return text;
    }

    HttpRequestMessage BuildRequest(
        HttpMethod method,
        string path,
        object? body,
        bool sandbox,
        string? idempotencyKey,
        string? clusterId)
    {
        var request = new HttpRequestMessage(method, _baseUrl + path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", _apiKey);
        if (idempotencyKey is not null)
            request.Headers.TryAddWithoutValidation("Idempotency-Key", idempotencyKey);
        if (!string.IsNullOrEmpty(clusterId))
            request.Headers.TryAddWithoutValidation("X-Capsule-Cluster-Id", clusterId);

        if (body is not null || sandbox)
        {
            var json = SerializeBody(body, sandbox);
            request.Content = new StringContent(json, Encoding.UTF8, "application/json");
        }

        return request;
    }

    static string SerializeBody(object? body, bool sandbox)
    {
        JsonNode node = body is null
            ? new JsonObject()
            : JsonSerializer.SerializeToNode(body, JsonOptions) ?? new JsonObject();

        if (sandbox)
        {
            if (node is not JsonObject obj)
            {
                obj = new JsonObject();
                node = obj;
            }
            obj["sandbox"] = true;
        }

        return node.ToJsonString();
    }

    static ApiException ToApiException(string text)
    {
        string? error = null;
        string? field = null;
        string? message = text;
        try
        {
            using var doc = JsonDocument.Parse(string.IsNullOrWhiteSpace(text) ? "{}" : text);
            if (doc.RootElement.ValueKind == JsonValueKind.Object)
            {
                if (doc.RootElement.TryGetProperty("error", out var errorEl))
                    error = errorEl.GetString();
                if (doc.RootElement.TryGetProperty("field", out var fieldEl))
                    field = fieldEl.GetString();
                if (doc.RootElement.TryGetProperty("message", out var messageEl))
                    message = messageEl.GetString();
            }
        }
        catch (JsonException)
        {
        }

        return new ApiException(error, field, message);
    }

    public void Dispose()
    {
        if (_ownsHttp)
            _http.Dispose();
    }
}
