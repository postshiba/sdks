<?php

namespace PostShiba;

class Analytics
{
    public function __construct(private PostShiba $client)
    {
    }

    /**
     * @param array{since?: string, until?: string, dimension?: string, min_processed?: int, compare?: bool, compare_since?: string, compare_until?: string} $query
     */
    public function get(array $query = []): mixed
    {
        return $this->client->request(
            'GET',
            '/api/v1/teams/'.$this->client->teamId().'/analytics'.PostShiba::query($query),
        );
    }
}
