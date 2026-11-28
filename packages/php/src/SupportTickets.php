<?php

namespace PostShiba;

class SupportTickets
{
    public function __construct(private PostShiba $client)
    {
    }

    public function list(?bool $all = null): mixed
    {
        return $this->client->request(
            'GET',
            '/api/v1/teams/'.$this->client->teamId().'/support_tickets'.PostShiba::query(['all' => $all]),
        );
    }

    public function get(string $id): mixed
    {
        return $this->client->request('GET', '/api/v1/support_tickets/'.$id);
    }

    public function create(array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/teams/'.$this->client->teamId().'/support_tickets', $params);
    }

    public function reply(string $id, array $params): mixed
    {
        return $this->client->request('POST', '/api/v1/support_tickets/'.$id.'/reply', $params);
    }
}
