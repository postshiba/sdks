<?php

namespace PostShiba;

class Emails
{
    public function __construct(private PostShiba $client)
    {
    }

    public function send(array $params, ?string $clusterId = null): mixed
    {
        $headers = [];
        if ($clusterId !== null && $clusterId !== '') {
            $headers['X-Capsule-Cluster-Id'] = (string) $clusterId;
        }

        return $this->client->request('POST', '/api/v1/emails', $params, $headers);
    }

    /**
     * Send up to 1,000 messages with Liquid variables. Takes no idempotency key: set `reference` and check listBulk before retrying.
     */
    public function sendBulk(array $params, ?string $clusterId = null): mixed
    {
        $headers = [];
        if ($clusterId !== null && $clusterId !== '') {
            $headers['X-Capsule-Cluster-Id'] = (string) $clusterId;
        }

        return $this->client->request('POST', '/api/v1/emails/bulk', $params, $headers);
    }

    public function listBulk(?string $reference = null): mixed
    {
        return $this->client->request('GET', '/api/v1/emails/bulk'.PostShiba::query(['reference' => $reference]));
    }

    public function getBulk(string $id): mixed
    {
        return $this->client->request('GET', '/api/v1/emails/bulk/'.$id);
    }

    public function sendOnCluster(string $clusterId, array $params, ?string $idempotencyKey = null, bool $sandbox = false): mixed
    {
        if ($sandbox) {
            $params = array_merge($params, ['sandbox' => true]);
        }

        $headers = [];
        if ($idempotencyKey !== null && $idempotencyKey !== '') {
            $headers['Idempotency-Key'] = $idempotencyKey;
        }

        return $this->client->request(
            'POST',
            '/api/v1/teams/'.$this->client->teamId().'/clusters/'.$clusterId.'/sends',
            $params,
            $headers,
        );
    }
}
