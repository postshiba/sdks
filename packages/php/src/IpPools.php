<?php

namespace PostShiba;

class IpPools
{
    public function __construct(private PostShiba $client)
    {
    }

    public function list(?string $classification = null): mixed
    {
        return $this->client->request(
            'GET',
            '/api/v1/teams/'.$this->client->teamId().'/ip_pools'.PostShiba::query(['classification' => $classification]),
        );
    }

    public function get(string $id): mixed
    {
        return $this->client->request('GET', '/api/v1/ip_pools/'.$id);
    }

    public function create(array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/teams/'.$this->client->teamId().'/ip_pools', $params);
    }

    public function update(string $id, array $params): mixed
    {
        return $this->client->request('PATCH', '/api/v1/ip_pools/'.$id, $params);
    }

    public function delete(string $id): mixed
    {
        return $this->client->request('DELETE', '/api/v1/ip_pools/'.$id);
    }

    public function addIp(string $id, array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/ip_pools/'.$id.'/add_ip', $params);
    }

    public function removeIp(string $id, array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/ip_pools/'.$id.'/remove_ip', $params);
    }

    public function attach(string $id, array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/ip_pools/'.$id.'/attach', $params);
    }

    public function detach(string $id, array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/ip_pools/'.$id.'/detach', $params);
    }
}
