<?php

namespace PostShiba;

class Tenants
{
    public function __construct(private PostShiba $client)
    {
    }

    public function list(): mixed
    {
        return $this->client->request('GET', '/api/v1/teams/'.$this->client->teamId().'/tenants');
    }

    public function get(string $id): mixed
    {
        return $this->client->request('GET', '/api/v1/tenants/'.$id);
    }

    public function create(array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/teams/'.$this->client->teamId().'/tenants', $params);
    }

    public function update(string $id, array $params): mixed
    {
        return $this->client->request('PATCH', '/api/v1/tenants/'.$id, $params);
    }

    public function suspend(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/tenants/'.$id.'/suspend');
    }

    public function resume(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/tenants/'.$id.'/resume');
    }

    public function delete(string $id): mixed
    {
        return $this->client->request('DELETE', '/api/v1/tenants/'.$id);
    }
}
