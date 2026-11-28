<?php

namespace PostShiba;

class SendingDomains
{
    public function __construct(private PostShiba $client)
    {
    }

    public function list(): mixed
    {
        return $this->client->request('GET', '/api/v1/teams/'.$this->client->teamId().'/sending_domains');
    }

    public function get(string $id): mixed
    {
        return $this->client->request('GET', '/api/v1/sending_domains/'.$id);
    }

    public function create(array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/teams/'.$this->client->teamId().'/sending_domains', $params);
    }

    public function update(string $id, array $params): mixed
    {
        return $this->client->request('PATCH', '/api/v1/sending_domains/'.$id, $params);
    }

    public function refresh(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/sending_domains/'.$id.'/refresh');
    }

    public function verify(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/sending_domains/'.$id.'/verify');
    }

    public function suspend(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/sending_domains/'.$id.'/suspend');
    }

    public function resume(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/sending_domains/'.$id.'/resume');
    }

    public function makePrimary(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/sending_domains/'.$id.'/make_primary');
    }

    public function delete(string $id): mixed
    {
        return $this->client->request('DELETE', '/api/v1/sending_domains/'.$id);
    }

    public function flushQueue(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/sending_domains/'.$id.'/flush_queue');
    }

    public function move(string $id, array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/sending_domains/'.$id.'/move', $params);
    }

    public function canISendThis(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/sending_domains/'.$id.'/can_i_send_this');
    }

    public function canISendThisResult(string $id, string $token): mixed
    {
        return $this->client->request(
            'GET',
            '/api/v1/sending_domains/'.$id.'/can_i_send_this'.PostShiba::query(['token' => $token]),
        );
    }
}
