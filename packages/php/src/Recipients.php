<?php

namespace PostShiba;

class Recipients
{
    public function __construct(private PostShiba $client)
    {
    }

    public function get(string $email): mixed
    {
        return $this->client->request(
            'GET',
            '/api/v1/teams/'.$this->client->teamId().'/recipients'.PostShiba::query(['email' => $email]),
        );
    }
}
