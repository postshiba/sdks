<?php

namespace PostShiba;

class ShieldSites
{
    public function __construct(private PostShiba $client)
    {
    }

    public function list(): mixed
    {
        return $this->client->request('GET', '/api/v1/teams/'.$this->client->teamId().'/shield_sites');
    }

    public function get(string $id): mixed
    {
        return $this->client->request('GET', '/api/v1/shield_sites/'.$id);
    }

    public function create(array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/teams/'.$this->client->teamId().'/shield_sites', $params);
    }

    public function update(string $id, array $params): mixed
    {
        return $this->client->request('PATCH', '/api/v1/shield_sites/'.$id, $params);
    }

    public function rotateSecret(string $id): mixed
    {
        return $this->client->request('POST', '/api/v1/shield_sites/'.$id.'/rotate_secret');
    }

    public function delete(string $id): mixed
    {
        return $this->client->request('DELETE', '/api/v1/shield_sites/'.$id);
    }
}
