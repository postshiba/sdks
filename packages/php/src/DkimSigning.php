<?php

namespace PostShiba;

class DkimSigning
{
    public function __construct(private PostShiba $client)
    {
    }

    public function get(): mixed
    {
        return $this->client->request('GET', '/api/v1/teams/'.$this->client->teamId().'/dkim_signing');
    }

    public function update(array $params): mixed
    {
        return $this->client->request('PATCH', '/api/v1/teams/'.$this->client->teamId().'/dkim_signing', $params);
    }
}
