<?php

namespace PostShiba\Tests;

use InvalidArgumentException;
use PHPUnit\Framework\TestCase;
use PostShiba\Error;
use PostShiba\PostShiba;
use PostShiba\Webhooks;

final class ClientTest extends TestCase
{
    private const FIXTURES = __DIR__.'/../../../fixtures/catalog';

    public function testBearerHeaderAndBaseUrlOverride(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('whoami'));
        $client = new PostShiba('tok_test', 'https://api.example.test/', 'KjkAJW', $http);

        $client->users->me();

        $this->assertSame('GET', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/users/me', $http->last()['url']);
        $this->assertSame('Bearer tok_test', $http->last()['headers']['Authorization']);
    }

    public function testDefaultBaseUrl(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('whoami'));
        $client = new PostShiba('tok_test', null, 'KjkAJW', $http);

        $client->users->me();

        $this->assertSame('https://app.postshiba.com/api/v1/users/me', $http->last()['url']);
    }

    public function testEmailsSendHappyPath(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('email_send_response'));
        $client = $this->client($http);

        $got = $client->emails->send($this->fixture('email_send_request'));

        $this->assertSame('POST', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/emails', $http->last()['url']);
        $this->assertSame($this->fixture('email_send_request'), json_decode($http->last()['body'], true));
        $this->assertTrue($got['queued']);
        $this->assertSame('abc@capsule.test', $got['message_id']);
        $this->assertArrayNotHasKey('X-Capsule-Cluster-Id', $http->last()['headers']);
    }

    public function testEmailsSendTemplate(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('email_send_template_response'));
        $client = $this->client($http);

        $got = $client->emails->send($this->fixture('email_send_template_request'));

        $this->assertSame('POST', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/emails', $http->last()['url']);
        $this->assertSame($this->fixture('email_send_template_request'), json_decode($http->last()['body'], true));
        $this->assertSame($this->fixture('email_send_template_response'), $got);
        $this->assertArrayNotHasKey('X-Capsule-Cluster-Id', $http->last()['headers']);
    }

    public function testEmailsSendWithClusterId(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('email_send_response'));
        $client = $this->client($http);

        $got = $client->emails->send($this->fixture('email_send_request'), 'NmQpXr');

        $this->assertSame('POST', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/emails', $http->last()['url']);
        $this->assertSame('NmQpXr', $http->last()['headers']['X-Capsule-Cluster-Id']);
        $this->assertSame($this->fixture('email_send_request'), json_decode($http->last()['body'], true));
        $this->assertTrue($got['queued']);
    }

    public function testSendOnClusterIdempotencyAndSandbox(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('email_sandbox_response'));
        $client = $this->client($http);

        $got = $client->emails->sendOnCluster("NmQpXr", $this->fixture('email_send_request'), 'idem-1', true);

        $this->assertSame('POST', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/teams/KjkAJW/clusters/NmQpXr/sends', $http->last()['url']);
        $this->assertSame('idem-1', $http->last()['headers']['Idempotency-Key']);
        $body = json_decode($http->last()['body'], true);
        $this->assertTrue($body['sandbox']);
        $this->assertSame('PostShiba test', $body['subject']);
        $this->assertFalse($got['queued']);
    }

    /**
     * @dataProvider operations
     */
    public function testOperation(string $name, string $method, string $path, ?string $request, string $response, bool $list, callable $call): void
    {
        $http = new FakeHttp();
        $payload = $this->fixture($response);
        $http->enqueueJson(200, $list ? [$payload] : $payload);
        $client = $this->client($http);

        $got = $call($client);

        $this->assertSame($method, $http->last()['method'], $name);
        $this->assertSame('https://api.example.test'.$path, $http->last()['url'], $name);
        $this->assertSame('Bearer tok_test', $http->last()['headers']['Authorization'], $name);
        if ($request !== null) {
            $this->assertSame($this->fixture($request), json_decode($http->last()['body'], true), $name);
        }
        $this->assertSame($list ? [$payload] : $payload, $got, $name);
    }

    public static function operations(): array
    {
        return [
            'users.me' => ['users.me', 'GET', '/api/v1/users/me', null, 'whoami', false, fn ($c) => $c->users->me()],
            'emails.send' => ['emails.send', 'POST', '/api/v1/emails', 'email_send_request', 'email_send_response', false, fn ($c) => $c->emails->send(self::load('email_send_request'))],
            'emails.sendOnCluster' => ['emails.sendOnCluster', 'POST', '/api/v1/teams/KjkAJW/clusters/NmQpXr/sends', 'email_send_request', 'email_sandbox_response', false, fn ($c) => $c->emails->sendOnCluster("NmQpXr", self::load('email_send_request'))],
            'clusters.list' => ['clusters.list', 'GET', '/api/v1/teams/KjkAJW/clusters', null, 'cluster', true, fn ($c) => $c->clusters->list()],
            'clusters.get' => ['clusters.get', 'GET', '/api/v1/clusters/NmQpXr', null, 'cluster', false, fn ($c) => $c->clusters->get("NmQpXr")],
            'clusters.create' => ['clusters.create', 'POST', '/api/v1/teams/KjkAJW/clusters', 'cluster_create_request', 'cluster', false, fn ($c) => $c->clusters->create(self::load('cluster_create_request'))],
            'clusters.update' => ['clusters.update', 'PATCH', '/api/v1/clusters/NmQpXr', 'cluster_update_request', 'cluster_updated', false, fn ($c) => $c->clusters->update("NmQpXr", self::load('cluster_update_request'))],
            'clusters.suspend' => ['clusters.suspend', 'POST', '/api/v1/clusters/NmQpXr/suspend', null, 'cluster_suspended', false, fn ($c) => $c->clusters->suspend("NmQpXr")],
            'clusters.resume' => ['clusters.resume', 'POST', '/api/v1/clusters/NmQpXr/resume', null, 'cluster', false, fn ($c) => $c->clusters->resume("NmQpXr")],
            'clusters.delete' => ['clusters.delete', 'DELETE', '/api/v1/clusters/NmQpXr', null, 'cluster_deprovisioned', false, fn ($c) => $c->clusters->delete("NmQpXr")],
            'clusters.boost' => ['clusters.boost', 'POST', '/api/v1/clusters/NmQpXr/boost', 'cluster_boost_request', 'cluster_boosted', false, fn ($c) => $c->clusters->boost("NmQpXr", self::load('cluster_boost_request'))],
            'clusters.extendBoost' => ['clusters.extendBoost', 'POST', '/api/v1/clusters/NmQpXr/extend_boost', 'cluster_extend_boost_request', 'cluster_boosted', false, fn ($c) => $c->clusters->extendBoost("NmQpXr", self::load('cluster_extend_boost_request'))],
            'clusters.cancelBoost' => ['clusters.cancelBoost', 'POST', '/api/v1/clusters/NmQpXr/cancel_boost', null, 'cluster', false, fn ($c) => $c->clusters->cancelBoost("NmQpXr")],
            'network.list' => ['network.list', 'GET', '/api/v1/teams/KjkAJW/network', null, 'network', true, fn ($c) => $c->network->list()],
            'network.create' => ['network.create', 'POST', '/api/v1/teams/KjkAJW/network', 'network_create_request', 'network_assigned', false, fn ($c) => $c->network->create(self::load('network_create_request'))],
            'network.assign' => ['network.assign', 'POST', '/api/v1/teams/KjkAJW/network/assign', 'network_create_request', 'network_dedicated', false, fn ($c) => $c->network->assign(self::load('network_create_request'))],
            'network.unassign' => ['network.unassign', 'POST', '/api/v1/teams/KjkAJW/network/unassign', 'network_create_request', 'network', false, fn ($c) => $c->network->unassign(self::load('network_create_request'))],
            'network.switch' => ['network.switch', 'POST', '/api/v1/teams/KjkAJW/network/switch', 'network_create_request', 'network_assigned', false, fn ($c) => $c->network->switch(self::load('network_create_request'))],
            'network.release' => ['network.release', 'POST', '/api/v1/teams/KjkAJW/network/release', 'network_release_request', 'network_released', false, fn ($c) => $c->network->release(self::load('network_release_request'))],
            'sendingDomains.list' => ['sendingDomains.list', 'GET', '/api/v1/teams/KjkAJW/sending_domains', null, 'sending_domain', true, fn ($c) => $c->sendingDomains->list()],
            'sendingDomains.get' => ['sendingDomains.get', 'GET', '/api/v1/sending_domains/HsVtYk', null, 'sending_domain', false, fn ($c) => $c->sendingDomains->get("HsVtYk")],
            'sendingDomains.create' => ['sendingDomains.create', 'POST', '/api/v1/teams/KjkAJW/sending_domains', 'sending_domain_create_request', 'sending_domain', false, fn ($c) => $c->sendingDomains->create(self::load('sending_domain_create_request'))],
            'sendingDomains.update' => ['sendingDomains.update', 'PATCH', '/api/v1/sending_domains/HsVtYk', 'sending_domain_update_request', 'sending_domain_updated', false, fn ($c) => $c->sendingDomains->update("HsVtYk", self::load('sending_domain_update_request'))],
            'sendingDomains.refresh' => ['sendingDomains.refresh', 'POST', '/api/v1/sending_domains/HsVtYk/refresh', null, 'sending_domain', false, fn ($c) => $c->sendingDomains->refresh("HsVtYk")],
            'sendingDomains.verify' => ['sendingDomains.verify', 'POST', '/api/v1/sending_domains/HsVtYk/verify', null, 'sending_domain', false, fn ($c) => $c->sendingDomains->verify("HsVtYk")],
            'sendingDomains.suspend' => ['sendingDomains.suspend', 'POST', '/api/v1/sending_domains/HsVtYk/suspend', null, 'sending_domain_suspended', false, fn ($c) => $c->sendingDomains->suspend("HsVtYk")],
            'sendingDomains.resume' => ['sendingDomains.resume', 'POST', '/api/v1/sending_domains/HsVtYk/resume', null, 'sending_domain', false, fn ($c) => $c->sendingDomains->resume("HsVtYk")],
            'sendingDomains.makePrimary' => ['sendingDomains.makePrimary', 'POST', '/api/v1/sending_domains/HsVtYk/make_primary', null, 'sending_domain_primary', false, fn ($c) => $c->sendingDomains->makePrimary("HsVtYk")],
            'sendingDomains.delete' => ['sendingDomains.delete', 'DELETE', '/api/v1/sending_domains/HsVtYk', null, 'empty', false, fn ($c) => $c->sendingDomains->delete("HsVtYk")],
            'tenants.list' => ['tenants.list', 'GET', '/api/v1/teams/KjkAJW/tenants', null, 'tenant', true, fn ($c) => $c->tenants->list()],
            'tenants.get' => ['tenants.get', 'GET', '/api/v1/tenants/WbLcFd', null, 'tenant', false, fn ($c) => $c->tenants->get("WbLcFd")],
            'tenants.create' => ['tenants.create', 'POST', '/api/v1/teams/KjkAJW/tenants', 'tenant_create_request', 'tenant', false, fn ($c) => $c->tenants->create(self::load('tenant_create_request'))],
            'tenants.delete' => ['tenants.delete', 'DELETE', '/api/v1/tenants/WbLcFd', null, 'empty', false, fn ($c) => $c->tenants->delete("WbLcFd")],
            'inboxes.list' => ['inboxes.list', 'GET', '/api/v1/teams/KjkAJW/inboxes', null, 'inbox_index', true, fn ($c) => $c->inboxes->list()],
            'inboxes.get' => ['inboxes.get', 'GET', '/api/v1/inboxes/PqRzMn', null, 'inbox', false, fn ($c) => $c->inboxes->get("PqRzMn")],
            'inboxes.create' => ['inboxes.create', 'POST', '/api/v1/teams/KjkAJW/inboxes', 'inbox_create_request', 'inbox', false, fn ($c) => $c->inboxes->create(self::load('inbox_create_request'))],
            'inboxes.verify' => ['inboxes.verify', 'POST', '/api/v1/inboxes/PqRzMn/verify', null, 'inbox_index', false, fn ($c) => $c->inboxes->verify("PqRzMn")],
            'inboxes.delete' => ['inboxes.delete', 'DELETE', '/api/v1/inboxes/PqRzMn', null, 'inbox_index', false, fn ($c) => $c->inboxes->delete("PqRzMn")],
            'messages.list' => ['messages.list', 'GET', '/api/v1/inboxes/PqRzMn/inbound_messages', null, 'message', true, fn ($c) => $c->messages->list("PqRzMn")],
            'messages.get' => ['messages.get', 'GET', '/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu', null, 'message_show', false, fn ($c) => $c->messages->get("PqRzMn", "GxTyVu")],
            'events.listTeam' => ['events.listTeam', 'GET', '/api/v1/teams/KjkAJW/message_events', null, 'event', true, fn ($c) => $c->events->listTeam()],
            'events.list' => ['events.list', 'GET', '/api/v1/teams/KjkAJW/clusters/NmQpXr/message_events', null, 'event', true, fn ($c) => $c->events->list("NmQpXr")],
            'events.get' => ['events.get', 'GET', '/api/v1/message_events/JkLmNp', null, 'event', false, fn ($c) => $c->events->get("JkLmNp")],
            'smtpCredentials.create' => ['smtpCredentials.create', 'POST', '/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials', 'smtp_credential_create_request', 'smtp_credential_create', false, fn ($c) => $c->smtpCredentials->create("NmQpXr", self::load('smtp_credential_create_request'))],
            'smtpCredentials.delete' => ['smtpCredentials.delete', 'DELETE', '/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq', null, 'smtp_credential_deleted', false, fn ($c) => $c->smtpCredentials->delete("NmQpXr", "RvWsXq")],
            'webhooks.list' => ['webhooks.list', 'GET', '/api/v1/teams/KjkAJW/webhook_endpoints', null, 'webhook', true, fn ($c) => $c->webhooks->list()],
            'webhooks.get' => ['webhooks.get', 'GET', '/api/v1/webhook_endpoints/CdFgHj', null, 'webhook_show', false, fn ($c) => $c->webhooks->get("CdFgHj")],
            'webhooks.create' => ['webhooks.create', 'POST', '/api/v1/teams/KjkAJW/webhook_endpoints', 'webhook_create_request', 'webhook_show', false, fn ($c) => $c->webhooks->create(self::load('webhook_create_request'))],
            'webhooks.update' => ['webhooks.update', 'PATCH', '/api/v1/webhook_endpoints/CdFgHj', 'webhook_update_request', 'webhook', false, fn ($c) => $c->webhooks->update("CdFgHj", self::load('webhook_update_request'))],
            'webhooks.delete' => ['webhooks.delete', 'DELETE', '/api/v1/webhook_endpoints/CdFgHj', null, 'empty', false, fn ($c) => $c->webhooks->delete("CdFgHj")],
            'templates.list' => ['templates.list', 'GET', '/api/v1/teams/KjkAJW/templates', null, 'template', true, fn ($c) => $c->templates->list()],
            'templates.get' => ['templates.get', 'GET', '/api/v1/templates/TpLmQr', null, 'template', false, fn ($c) => $c->templates->get("TpLmQr")],
            'templates.create' => ['templates.create', 'POST', '/api/v1/teams/KjkAJW/templates', 'template_create_request', 'template', false, fn ($c) => $c->templates->create(self::load('template_create_request'))],
            'templates.update' => ['templates.update', 'PATCH', '/api/v1/templates/TpLmQr', 'template_update_request', 'template_updated', false, fn ($c) => $c->templates->update("TpLmQr", self::load('template_update_request'))],
            'templates.publish' => ['templates.publish', 'POST', '/api/v1/templates/TpLmQr/publish', null, 'template', false, fn ($c) => $c->templates->publish("TpLmQr")],
            'templates.duplicate' => ['templates.duplicate', 'POST', '/api/v1/templates/TpLmQr/duplicate', null, 'template_duplicated', false, fn ($c) => $c->templates->duplicate("TpLmQr")],
            'templates.delete' => ['templates.delete', 'DELETE', '/api/v1/templates/TpLmQr', null, 'empty', false, fn ($c) => $c->templates->delete("TpLmQr")],
            'suppressions.list' => ['suppressions.list', 'GET', '/api/v1/teams/KjkAJW/suppressions', null, 'suppression', true, fn ($c) => $c->suppressions->list()],
            'suppressions.create' => ['suppressions.create', 'POST', '/api/v1/teams/KjkAJW/suppressions', 'suppression_create_request', 'suppression', false, fn ($c) => $c->suppressions->create(self::load('suppression_create_request'))],
            'suppressions.import' => ['suppressions.import', 'POST', '/api/v1/teams/KjkAJW/suppressions/import', 'suppression_import_request', 'suppression_import', false, fn ($c) => $c->suppressions->import(self::load('suppression_import_request'))],
            'suppressions.delete' => ['suppressions.delete', 'DELETE', '/api/v1/suppressions/YtReWq', null, 'empty', false, fn ($c) => $c->suppressions->delete("YtReWq")],
            'firewall.get' => ['firewall.get', 'GET', '/api/v1/teams/KjkAJW/firewall', null, 'firewall', false, fn ($c) => $c->firewall->get()],
            'firewall.update' => ['firewall.update', 'PATCH', '/api/v1/teams/KjkAJW/firewall', 'firewall_update_request', 'firewall', false, fn ($c) => $c->firewall->update(self::load('firewall_update_request'))],
            'firewall.addEntry' => ['firewall.addEntry', 'POST', '/api/v1/teams/KjkAJW/firewall_entries', 'firewall_entry_create_request', 'firewall_entry', false, fn ($c) => $c->firewall->addEntry(self::load('firewall_entry_create_request'))],
            'firewall.deleteEntry' => ['firewall.deleteEntry', 'DELETE', '/api/v1/firewall_entries/BnMkLo', null, 'empty', false, fn ($c) => $c->firewall->deleteEntry("BnMkLo")],
            'emails.sendBulk' => ['emails.sendBulk', 'POST', '/api/v1/emails/bulk', 'bulk_send_request', 'bulk_send_accepted', false, fn ($c) => $c->emails->sendBulk(self::load('bulk_send_request'))],
            'emails.listBulk' => ['emails.listBulk', 'GET', '/api/v1/emails/bulk?reference=invites-2026-11-28', null, 'bulk_send_list', false, fn ($c) => $c->emails->listBulk('invites-2026-11-28')],
            'emails.getBulk' => ['emails.getBulk', 'GET', '/api/v1/emails/bulk/bLkSnD', null, 'bulk_send', false, fn ($c) => $c->emails->getBulk("bLkSnD")],
            'clusters.reactivate' => ['clusters.reactivate', 'POST', '/api/v1/clusters/NmQpXr/reactivate', null, 'cluster_reactivated', false, fn ($c) => $c->clusters->reactivate("NmQpXr")],
            'clusters.setAutoBoost' => ['clusters.setAutoBoost', 'PATCH', '/api/v1/clusters/NmQpXr/auto_boost', 'cluster_auto_boost_request', 'cluster_auto_boost', false, fn ($c) => $c->clusters->setAutoBoost("NmQpXr", self::load('cluster_auto_boost_request'))],
            'network.warmup' => ['network.warmup', 'POST', '/api/v1/teams/KjkAJW/network/warmup', 'network_warmup_request', 'network_warmup', false, fn ($c) => $c->network->warmup(self::load('network_warmup_request'))],
            'ipPools.list' => ['ipPools.list', 'GET', '/api/v1/teams/KjkAJW/ip_pools?classification=bulk', null, 'ip_pool_list', false, fn ($c) => $c->ipPools->list('bulk')],
            'ipPools.get' => ['ipPools.get', 'GET', '/api/v1/ip_pools/PoOlIp', null, 'ip_pool', false, fn ($c) => $c->ipPools->get("PoOlIp")],
            'ipPools.create' => ['ipPools.create', 'POST', '/api/v1/teams/KjkAJW/ip_pools', 'ip_pool_create_request', 'ip_pool_created', false, fn ($c) => $c->ipPools->create(self::load('ip_pool_create_request'))],
            'ipPools.update' => ['ipPools.update', 'PATCH', '/api/v1/ip_pools/PoOlIp', 'ip_pool_update_request', 'ip_pool_updated', false, fn ($c) => $c->ipPools->update("PoOlIp", self::load('ip_pool_update_request'))],
            'ipPools.delete' => ['ipPools.delete', 'DELETE', '/api/v1/ip_pools/PoOlIp', null, 'ip_pool_deleted', false, fn ($c) => $c->ipPools->delete("PoOlIp")],
            'ipPools.addIp' => ['ipPools.addIp', 'POST', '/api/v1/ip_pools/PoOlIp/add_ip', 'ip_pool_add_ip_request', 'ip_pool_ip_added', false, fn ($c) => $c->ipPools->addIp("PoOlIp", self::load('ip_pool_add_ip_request'))],
            'ipPools.removeIp' => ['ipPools.removeIp', 'POST', '/api/v1/ip_pools/PoOlIp/remove_ip', 'ip_pool_remove_ip_request', 'ip_pool_ip_removed', false, fn ($c) => $c->ipPools->removeIp("PoOlIp", self::load('ip_pool_remove_ip_request'))],
            'ipPools.attach' => ['ipPools.attach', 'POST', '/api/v1/ip_pools/PoOlIp/attach', 'ip_pool_attach_request', 'ip_pool_attached', false, fn ($c) => $c->ipPools->attach("PoOlIp", self::load('ip_pool_attach_request'))],
            'ipPools.detach' => ['ipPools.detach', 'POST', '/api/v1/ip_pools/PoOlIp/detach', 'ip_pool_attach_request', 'ip_pool_detached', false, fn ($c) => $c->ipPools->detach("PoOlIp", self::load('ip_pool_attach_request'))],
            'sendingDomains.flushQueue' => ['sendingDomains.flushQueue', 'POST', '/api/v1/sending_domains/HsVtYk/flush_queue', null, 'sending_domain_flushed', false, fn ($c) => $c->sendingDomains->flushQueue("HsVtYk")],
            'sendingDomains.move' => ['sendingDomains.move', 'POST', '/api/v1/sending_domains/HsVtYk/move', 'sending_domain_move_request', 'sending_domain_moved', false, fn ($c) => $c->sendingDomains->move("HsVtYk", self::load('sending_domain_move_request'))],
            'sendingDomains.canISendThis' => ['sendingDomains.canISendThis', 'POST', '/api/v1/sending_domains/HsVtYk/can_i_send_this', null, 'can_i_send_this_started', false, fn ($c) => $c->sendingDomains->canISendThis("HsVtYk")],
            'sendingDomains.canISendThisResult' => ['sendingDomains.canISendThisResult', 'GET', '/api/v1/sending_domains/HsVtYk/can_i_send_this?token=tok_cist', null, 'can_i_send_this_ready', false, fn ($c) => $c->sendingDomains->canISendThisResult("HsVtYk", 'tok_cist')],
            'tenants.update' => ['tenants.update', 'PATCH', '/api/v1/tenants/WbLcFd', 'tenant_update_request', 'tenant_updated', false, fn ($c) => $c->tenants->update("WbLcFd", self::load('tenant_update_request'))],
            'tenants.suspend' => ['tenants.suspend', 'POST', '/api/v1/tenants/WbLcFd/suspend', null, 'tenant_suspended', false, fn ($c) => $c->tenants->suspend("WbLcFd")],
            'tenants.resume' => ['tenants.resume', 'POST', '/api/v1/tenants/WbLcFd/resume', null, 'tenant_resumed', false, fn ($c) => $c->tenants->resume("WbLcFd")],
            'inboxes.update' => ['inboxes.update', 'PATCH', '/api/v1/inboxes/PqRzMn', 'inbox_update_request', 'inbox_updated', false, fn ($c) => $c->inboxes->update("PqRzMn", self::load('inbox_update_request'))],
            'outboundMessages.list' => ['outboundMessages.list', 'GET', '/api/v1/teams/KjkAJW/outbound_messages?q=receipt&before=OuTbMs&limit=25', null, 'outbound_message_list', false, fn ($c) => $c->outboundMessages->list(['q' => 'receipt', 'before' => 'OuTbMs', 'limit' => 25])],
            'outboundMessages.get' => ['outboundMessages.get', 'GET', '/api/v1/outbound_messages/OuTbMs', null, 'outbound_message', false, fn ($c) => $c->outboundMessages->get("OuTbMs")],
            'outboundRetention.get' => ['outboundRetention.get', 'GET', '/api/v1/teams/KjkAJW/outbound_retention', null, 'outbound_retention', false, fn ($c) => $c->outboundRetention->get()],
            'outboundRetention.update' => ['outboundRetention.update', 'PATCH', '/api/v1/teams/KjkAJW/outbound_retention', 'outbound_retention_update_request', 'outbound_retention_updated', false, fn ($c) => $c->outboundRetention->update(self::load('outbound_retention_update_request'))],
            'dkimSigning.get' => ['dkimSigning.get', 'GET', '/api/v1/teams/KjkAJW/dkim_signing', null, 'dkim_signing', false, fn ($c) => $c->dkimSigning->get()],
            'dkimSigning.update' => ['dkimSigning.update', 'PATCH', '/api/v1/teams/KjkAJW/dkim_signing', 'dkim_signing_update_request', 'dkim_signing_updated', false, fn ($c) => $c->dkimSigning->update(self::load('dkim_signing_update_request'))],
            'recipients.get' => ['recipients.get', 'GET', '/api/v1/teams/KjkAJW/recipients?email=dest%40example.com', null, 'recipient', false, fn ($c) => $c->recipients->get('dest@example.com')],
            'analytics.get' => ['analytics.get', 'GET', '/api/v1/teams/KjkAJW/analytics?since=2026-09-15&until=2026-09-16&dimension=mx_provider&min_processed=5&compare=true&compare_since=2026-09-14&compare_until=2026-09-15', null, 'analytics', false, fn ($c) => $c->analytics->get(['since' => '2026-09-15', 'until' => '2026-09-16', 'dimension' => 'mx_provider', 'min_processed' => 5, 'compare' => true, 'compare_since' => '2026-09-14', 'compare_until' => '2026-09-15'])],
            'status.get' => ['status.get', 'GET', '/api/v1/teams/KjkAJW/status', null, 'status', false, fn ($c) => $c->status->get()],
            'plannedSends.list' => ['plannedSends.list', 'GET', '/api/v1/teams/KjkAJW/planned_sends', null, 'planned_send_list', false, fn ($c) => $c->plannedSends->list()],
            'plannedSends.get' => ['plannedSends.get', 'GET', '/api/v1/planned_sends/PlAnSd', null, 'planned_send', false, fn ($c) => $c->plannedSends->get("PlAnSd")],
            'plannedSends.create' => ['plannedSends.create', 'POST', '/api/v1/teams/KjkAJW/planned_sends', 'planned_send_create_request', 'planned_send_created', false, fn ($c) => $c->plannedSends->create(self::load('planned_send_create_request'))],
            'plannedSends.cancel' => ['plannedSends.cancel', 'DELETE', '/api/v1/planned_sends/PlAnSd', null, 'planned_send_cancelled', false, fn ($c) => $c->plannedSends->cancel("PlAnSd")],
            'supportTickets.list' => ['supportTickets.list', 'GET', '/api/v1/teams/KjkAJW/support_tickets?all=true', null, 'support_ticket_list', false, fn ($c) => $c->supportTickets->list(true)],
            'supportTickets.get' => ['supportTickets.get', 'GET', '/api/v1/support_tickets/SuPtKt', null, 'support_ticket', false, fn ($c) => $c->supportTickets->get("SuPtKt")],
            'supportTickets.create' => ['supportTickets.create', 'POST', '/api/v1/teams/KjkAJW/support_tickets', 'support_ticket_create_request', 'support_ticket_created', false, fn ($c) => $c->supportTickets->create(self::load('support_ticket_create_request'))],
            'supportTickets.reply' => ['supportTickets.reply', 'POST', '/api/v1/support_tickets/SuPtKt/reply', 'support_ticket_reply_request', 'support_ticket_replied', false, fn ($c) => $c->supportTickets->reply("SuPtKt", self::load('support_ticket_reply_request'))],
            'smtpCredentials.enable' => ['smtpCredentials.enable', 'POST', '/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq/enable', null, 'smtp_credential_enabled', false, fn ($c) => $c->smtpCredentials->enable("NmQpXr", "RvWsXq")],
            'webhooks.sendTest' => ['webhooks.sendTest', 'POST', '/api/v1/webhook_endpoints/CdFgHj/send_test', null, 'webhook_send_test', false, fn ($c) => $c->webhooks->sendTest("CdFgHj")],
            'suppressions.bulkDelete' => ['suppressions.bulkDelete', 'POST', '/api/v1/teams/KjkAJW/suppressions/bulk_delete', 'suppression_bulk_delete_request', 'suppression_bulk_delete', false, fn ($c) => $c->suppressions->bulkDelete(self::load('suppression_bulk_delete_request'))],
            'shieldSites.list' => ['shieldSites.list', 'GET', '/api/v1/teams/KjkAJW/shield_sites', null, 'shield_site_list', false, fn ($c) => $c->shieldSites->list()],
            'shieldSites.get' => ['shieldSites.get', 'GET', '/api/v1/shield_sites/ShLdSt', null, 'shield_site', false, fn ($c) => $c->shieldSites->get("ShLdSt")],
            'shieldSites.create' => ['shieldSites.create', 'POST', '/api/v1/teams/KjkAJW/shield_sites', 'shield_site_create_request', 'shield_site_created', false, fn ($c) => $c->shieldSites->create(self::load('shield_site_create_request'))],
            'shieldSites.update' => ['shieldSites.update', 'PATCH', '/api/v1/shield_sites/ShLdSt', 'shield_site_update_request', 'shield_site_updated', false, fn ($c) => $c->shieldSites->update("ShLdSt", self::load('shield_site_update_request'))],
            'shieldSites.rotateSecret' => ['shieldSites.rotateSecret', 'POST', '/api/v1/shield_sites/ShLdSt/rotate_secret', null, 'shield_site_rotated', false, fn ($c) => $c->shieldSites->rotateSecret("ShLdSt")],
            'shieldSites.delete' => ['shieldSites.delete', 'DELETE', '/api/v1/shield_sites/ShLdSt', null, 'empty', false, fn ($c) => $c->shieldSites->delete("ShLdSt")],
        ];
    }

    public function testDownloadAttachmentPath(): void
    {
        $http = new FakeHttp();
        $http->enqueue(200, 'PNGDATA');
        $client = $this->client($http);

        $got = $client->messages->downloadAttachment('PqRzMn', 'GxTyVu', 1);

        $this->assertSame('GET', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu/attachments/1', $http->last()['url']);
        $this->assertSame('PNGDATA', $got);
    }

    public function testSendBulkWithClusterIdAndNoIdempotencyKey(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('bulk_send_accepted'));
        $client = $this->client($http);

        $got = $client->emails->sendBulk($this->fixture('bulk_send_request'), 'NmQpXr');

        $this->assertSame('POST', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/emails/bulk', $http->last()['url']);
        $this->assertSame('NmQpXr', $http->last()['headers']['X-Capsule-Cluster-Id']);
        $this->assertArrayNotHasKey('Idempotency-Key', $http->last()['headers']);
        $this->assertSame($this->fixture('bulk_send_request'), json_decode($http->last()['body'], true));
        $this->assertSame($this->fixture('bulk_send_accepted'), $got);
    }

    public function testSendBulkWithoutClusterIdOmitsHeader(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('bulk_send_accepted'));
        $client = $this->client($http);

        $client->emails->sendBulk($this->fixture('bulk_send_request'));

        $this->assertArrayNotHasKey('X-Capsule-Cluster-Id', $http->last()['headers']);
        $this->assertArrayNotHasKey('Idempotency-Key', $http->last()['headers']);
    }

    public function testOptionalQueryParametersAreOmittedWhenUnset(): void
    {
        $http = new FakeHttp();
        $client = $this->client($http);

        $client->emails->listBulk();
        $this->assertSame('https://api.example.test/api/v1/emails/bulk', $http->last()['url']);
        $client->ipPools->list();
        $this->assertSame('https://api.example.test/api/v1/teams/KjkAJW/ip_pools', $http->last()['url']);
        $client->outboundMessages->list(['limit' => 10]);
        $this->assertSame('https://api.example.test/api/v1/teams/KjkAJW/outbound_messages?limit=10', $http->last()['url']);
        $client->analytics->get();
        $this->assertSame('https://api.example.test/api/v1/teams/KjkAJW/analytics', $http->last()['url']);
        $client->analytics->get(['compare' => false]);
        $this->assertSame('https://api.example.test/api/v1/teams/KjkAJW/analytics?compare=false', $http->last()['url']);
        $client->supportTickets->list();
        $this->assertSame('https://api.example.test/api/v1/teams/KjkAJW/support_tickets', $http->last()['url']);
        $client->supportTickets->list(false);
        $this->assertSame('https://api.example.test/api/v1/teams/KjkAJW/support_tickets?all=false', $http->last()['url']);
    }

    public function testOutboundMessageRawReturnsString(): void
    {
        $http = new FakeHttp();
        $mime = "From: hello@mail.example.com\r\nTo: you@example.com\r\nSubject: Your receipt\r\n\r\nThanks";
        $http->enqueue(200, $mime);
        $client = $this->client($http);

        $got = $client->outboundMessages->raw('OuTbMs');

        $this->assertSame('GET', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/outbound_messages/OuTbMs/raw', $http->last()['url']);
        $this->assertSame($mime, $got);
    }

    public function testOutboundMessageDownloadAttachmentPath(): void
    {
        $http = new FakeHttp();
        $http->enqueue(200, 'PNGDATA');
        $client = $this->client($http);

        $got = $client->outboundMessages->downloadAttachment('OuTbMs', 1);

        $this->assertSame('GET', $http->last()['method']);
        $this->assertSame('https://api.example.test/api/v1/outbound_messages/OuTbMs/attachments/1', $http->last()['url']);
        $this->assertSame('PNGDATA', $got);
    }

    public function testError403(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(403, $this->fixture('error_403'));
        $client = $this->client($http);

        try {
            $client->emails->send($this->fixture('email_send_request'));
            $this->fail('expected Error');
        } catch (Error $e) {
            $this->assertSame('cluster_not_ready', $e->error);
            $this->assertSame('cluster', $e->field);
            $this->assertSame('No sending-ready cluster on this team', $e->getMessage());
            $this->assertSame(403, $e->status);
        }
    }

    public function testError422(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(422, $this->fixture('error_422'));
        $client = $this->client($http);

        try {
            $client->emails->send($this->fixture('email_send_request'));
            $this->fail('expected Error');
        } catch (Error $e) {
            $this->assertSame('invalid', $e->error);
            $this->assertSame('from', $e->field);
            $this->assertSame('From domain is not verified', $e->getMessage());
            $this->assertSame(422, $e->status);
        }
    }

    public function testWebhookVerifyAcceptAndReject(): void
    {
        $fix = $this->fixture('webhook_verify');

        $this->assertTrue(Webhooks::verify($fix['secret'], $fix['timestamp'], $fix['body'], $fix['signature']));
        $this->assertFalse(Webhooks::verify($fix['secret'], $fix['timestamp'], $fix['body'], 'sha256=deadbeef'));
        $this->assertFalse(Webhooks::verify($fix['secret'], $fix['timestamp'], '[]', $fix['signature']));
    }

    public function testSmtpPasswordOnCreateAbsentOnDelete(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, $this->fixture('smtp_credential_create'));
        $http->enqueueJson(200, $this->fixture('smtp_credential_deleted'));
        $client = $this->client($http);

        $created = $client->smtpCredentials->create("NmQpXr", $this->fixture('smtp_credential_create_request'));
        $deleted = $client->smtpCredentials->delete("NmQpXr", "RvWsXq");

        $this->assertSame('once-only-password', $created['password']);
        $this->assertArrayNotHasKey('password', $deleted);
    }

    public function testWebhookSecretOmittedOnListAndUpdatePresentOnGetCreate(): void
    {
        $http = new FakeHttp();
        $http->enqueueJson(200, [$this->fixture('webhook')]);
        $http->enqueueJson(200, $this->fixture('webhook_show'));
        $http->enqueueJson(200, $this->fixture('webhook_show'));
        $http->enqueueJson(200, $this->fixture('webhook'));
        $client = $this->client($http);

        $listed = $client->webhooks->list();
        $shown = $client->webhooks->get("CdFgHj");
        $created = $client->webhooks->create($this->fixture('webhook_create_request'));
        $updated = $client->webhooks->update("CdFgHj", $this->fixture('webhook_update_request'));

        $this->assertArrayNotHasKey('secret', $listed[0]);
        $this->assertSame('hex-secret', $shown['secret']);
        $this->assertSame('hex-secret', $created['secret']);
        $this->assertSame($this->fixture('webhook'), $updated);
        $this->assertArrayNotHasKey('secret', $updated);
    }

    public function testMissingTeamIdRaises(): void
    {
        $client = new PostShiba('tok_test', 'https://api.example.test', null, new FakeHttp());

        $this->expectException(InvalidArgumentException::class);
        $this->expectExceptionMessage('teamId is required');
        $client->clusters->list();
    }

    public function testCoreAutoloadsWithoutFrameworks(): void
    {
        $this->assertFalse(class_exists(\Illuminate\Support\ServiceProvider::class, false));
        $this->assertFalse(class_exists(\Symfony\Component\Mailer\Transport\AbstractTransport::class, false));
        $this->assertTrue(class_exists(PostShiba::class));
    }

    private function client(FakeHttp $http): PostShiba
    {
        return new PostShiba('tok_test', 'https://api.example.test', 'KjkAJW', $http);
    }

    private function fixture(string $name): array
    {
        return self::load($name);
    }

    public static function load(string $name): array
    {
        return json_decode(file_get_contents(self::FIXTURES.'/'.$name.'.json'), true, 512, JSON_THROW_ON_ERROR);
    }
}
