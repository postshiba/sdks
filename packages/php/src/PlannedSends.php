<?php

namespace PostShiba;

class PlannedSends
{
    public function __construct(private PostShiba $client)
    {
    }

    public function list(): mixed
    {
        return $this->client->request('GET', '/api/v1/teams/'.$this->client->teamId().'/planned_sends');
    }

    public function get(string $id): mixed
    {
        return $this->client->request('GET', '/api/v1/planned_sends/'.$id);
    }

    public function create(array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/teams/'.$this->client->teamId().'/planned_sends', $params);
    }

    public function cancel(string $id): mixed
    {
        return $this->client->request('DELETE', '/api/v1/planned_sends/'.$id);
    }
}
