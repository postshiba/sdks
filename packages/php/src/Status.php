<?php

namespace PostShiba;

class Status
{
    public function __construct(private PostShiba $client)
    {
    }

    public function get(): mixed
    {
        return $this->client->request('GET', '/api/v1/teams/'.$this->client->teamId().'/status');
    }
}
