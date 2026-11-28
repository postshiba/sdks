<?php

namespace PostShiba;

class OutboundMessages
{
    public function __construct(private PostShiba $client)
    {
    }

    /**
     * @param array{q?: string, before?: string, limit?: int} $query
     */
    public function list(array $query = []): mixed
    {
        return $this->client->request(
            'GET',
            '/api/v1/teams/'.$this->client->teamId().'/outbound_messages'.PostShiba::query($query),
        );
    }

    public function get(string $id): mixed
    {
        return $this->client->request('GET', '/api/v1/outbound_messages/'.$id);
    }

    /**
     * The stored message as `message/rfc822` text.
     */
    public function raw(string $id): string
    {
        return $this->client->request('GET', '/api/v1/outbound_messages/'.$id.'/raw', null, [], true);
    }

    public function downloadAttachment(string $id, int $index): string
    {
        return $this->client->request(
            'GET',
            '/api/v1/outbound_messages/'.$id.'/attachments/'.$index,
            null,
            [],
            true,
        );
    }
}
