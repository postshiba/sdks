<?php

namespace PostShiba;

class PostShiba
{
    public const DEFAULT_BASE_URL = 'https://app.postshiba.com';

    public Users $users;
    public Emails $emails;
    public Clusters $clusters;
    public Network $network;
    public SendingDomains $sendingDomains;
    public Tenants $tenants;
    public Inboxes $inboxes;
    public Messages $messages;
    public Events $events;
    public SmtpCredentials $smtpCredentials;
    public Webhooks $webhooks;
    public Templates $templates;
    public Suppressions $suppressions;
    public Firewall $firewall;
    public IpPools $ipPools;
    public OutboundMessages $outboundMessages;
    public OutboundRetention $outboundRetention;
    public DkimSigning $dkimSigning;
    public Recipients $recipients;
    public Analytics $analytics;
    public Status $status;
    public PlannedSends $plannedSends;
    public SupportTickets $supportTickets;
    public ShieldSites $shieldSites;

    private string $baseUrl;
    private Http $http;

    public function __construct(
        private string $apiKey,
        ?string $baseUrl = null,
        private ?string $teamId = null,
        ?Http $http = null,
    ) {
        $this->baseUrl = rtrim($baseUrl ?? self::DEFAULT_BASE_URL, '/');
        $this->http = $http ?? new StreamHttp();
        $this->users = new Users($this);
        $this->emails = new Emails($this);
        $this->clusters = new Clusters($this);
        $this->network = new Network($this);
        $this->sendingDomains = new SendingDomains($this);
        $this->tenants = new Tenants($this);
        $this->inboxes = new Inboxes($this);
        $this->messages = new Messages($this);
        $this->events = new Events($this);
        $this->smtpCredentials = new SmtpCredentials($this);
        $this->webhooks = new Webhooks($this);
        $this->templates = new Templates($this);
        $this->suppressions = new Suppressions($this);
        $this->firewall = new Firewall($this);
        $this->ipPools = new IpPools($this);
        $this->outboundMessages = new OutboundMessages($this);
        $this->outboundRetention = new OutboundRetention($this);
        $this->dkimSigning = new DkimSigning($this);
        $this->recipients = new Recipients($this);
        $this->analytics = new Analytics($this);
        $this->status = new Status($this);
        $this->plannedSends = new PlannedSends($this);
        $this->supportTickets = new SupportTickets($this);
        $this->shieldSites = new ShieldSites($this);
    }

    public function teamId(): string
    {
        if ($this->teamId === null || $this->teamId === '') {
            throw new \InvalidArgumentException('teamId is required');
        }

        return (string) $this->teamId;
    }

    /**
     * Build a query string from the parameters the caller set. Nulls are dropped; booleans go as `true` or `false`.
     *
     * @param array<string, mixed> $params
     */
    public static function query(array $params): string
    {
        $pairs = [];
        foreach ($params as $name => $value) {
            if ($value === null) {
                continue;
            }
            if (is_bool($value)) {
                $value = $value ? 'true' : 'false';
            }
            $pairs[] = rawurlencode((string) $name).'='.rawurlencode((string) $value);
        }

        return $pairs === [] ? '' : '?'.implode('&', $pairs);
    }

    /**
     * @param array<string, string> $headers
     */
    public function request(string $method, string $path, mixed $json = null, array $headers = [], bool $raw = false): mixed
    {
        $body = null;
        $reqHeaders = [
            'Authorization' => 'Bearer '.$this->apiKey,
            'Accept' => 'application/json',
        ];
        if ($json !== null) {
            $body = json_encode($json, JSON_THROW_ON_ERROR);
            $reqHeaders['Content-Type'] = 'application/json';
        }
        foreach ($headers as $name => $value) {
            $reqHeaders[$name] = $value;
        }

        $res = $this->http->send($method, $this->baseUrl.$path, $reqHeaders, $body);
        $status = $res['status'];
        $rawBody = $res['body'];

        if ($status < 200 || $status >= 300) {
            $data = json_decode($rawBody, true);
            if (!is_array($data)) {
                $data = [];
            }
            throw new Error(
                isset($data['error']) && is_string($data['error']) ? $data['error'] : 'http_error',
                isset($data['field']) && is_string($data['field']) ? $data['field'] : null,
                isset($data['message']) && is_string($data['message']) ? $data['message'] : $rawBody,
                $status,
            );
        }

        if ($raw) {
            return $rawBody;
        }

        if ($rawBody === '') {
            return [];
        }

        return json_decode($rawBody, true);
    }
}
