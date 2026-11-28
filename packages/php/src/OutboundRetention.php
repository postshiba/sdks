<?php

namespace PostShiba;

class OutboundRetention
{
    public function __construct(private PostShiba $client)
    {
    }

    public function get(): mixed
    {
        return $this->client->request('GET', '/api/v1/teams/'.$this->client->teamId().'/outbound_retention');
    }

    public function update(array $params): mixed
    {
        return $this->client->request('PATCH', '/api/v1/teams/'.$this->client->teamId().'/outbound_retention', $params);
    }
}
