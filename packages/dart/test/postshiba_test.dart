import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:postshiba/postshiba.dart';
import 'package:test/test.dart';

final catalog = Directory('../../fixtures/catalog');

dynamic fixture(String name) {
  return jsonDecode(File('${catalog.path}/$name.json').readAsStringSync());
}

Map<String, dynamic> fixtureMap(String name) {
  return Map<String, dynamic>.from(fixture(name) as Map);
}

typedef Invoke = Future<dynamic> Function(PostShiba client);

class Call {
  const Call(
    this.name,
    this.method,
    this.path,
    this.invoke, {
    this.body,
    this.response,
    this.list = false,
    this.query,
  });

  final String name;
  final String method;
  final String path;
  final Invoke invoke;
  final String? body;
  final String? response;
  final bool list;
  final Map<String, String>? query;
}

final operations = <Call>[
  Call('users.me', 'GET', '/api/v1/users/me', (c) => c.users.me(),
      response: 'whoami'),
  Call(
    'emails.send',
    'POST',
    '/api/v1/emails',
    (c) => c.emails.send(fixtureMap('email_send_request')),
    body: 'email_send_request',
    response: 'email_send_response',
  ),
  Call('clusters.list', 'GET', '/api/v1/teams/KjkAJW/clusters',
      (c) => c.clusters.list(),
      response: 'cluster', list: true),
  Call('clusters.get', 'GET', '/api/v1/clusters/NmQpXr',
      (c) => c.clusters.get("NmQpXr"),
      response: 'cluster'),
  Call(
    'clusters.create',
    'POST',
    '/api/v1/teams/KjkAJW/clusters',
    (c) => c.clusters.create(fixtureMap('cluster_create_request')),
    body: 'cluster_create_request',
    response: 'cluster',
  ),
  Call(
    'clusters.update',
    'PATCH',
    '/api/v1/clusters/NmQpXr',
    (c) => c.clusters.update("NmQpXr", fixtureMap('cluster_update_request')),
    body: 'cluster_update_request',
    response: 'cluster_updated',
  ),
  Call('clusters.suspend', 'POST', '/api/v1/clusters/NmQpXr/suspend',
      (c) => c.clusters.suspend("NmQpXr"),
      response: 'cluster_suspended'),
  Call('clusters.resume', 'POST', '/api/v1/clusters/NmQpXr/resume',
      (c) => c.clusters.resume("NmQpXr"),
      response: 'cluster'),
  Call('clusters.delete', 'DELETE', '/api/v1/clusters/NmQpXr',
      (c) => c.clusters.delete("NmQpXr"),
      response: 'cluster_deprovisioned'),
  Call(
    'clusters.boost',
    'POST',
    '/api/v1/clusters/NmQpXr/boost',
    (c) => c.clusters.boost("NmQpXr", fixtureMap('cluster_boost_request')),
    body: 'cluster_boost_request',
    response: 'cluster_boosted',
  ),
  Call(
    'clusters.extendBoost',
    'POST',
    '/api/v1/clusters/NmQpXr/extend_boost',
    (c) => c.clusters
        .extendBoost("NmQpXr", fixtureMap('cluster_extend_boost_request')),
    body: 'cluster_extend_boost_request',
    response: 'cluster_boosted',
  ),
  Call('clusters.cancelBoost', 'POST', '/api/v1/clusters/NmQpXr/cancel_boost',
      (c) => c.clusters.cancelBoost("NmQpXr"),
      response: 'cluster'),
  Call('network.list', 'GET', '/api/v1/teams/KjkAJW/network',
      (c) => c.network.list(),
      response: 'network', list: true),
  Call(
    'network.create',
    'POST',
    '/api/v1/teams/KjkAJW/network',
    (c) => c.network.create(fixtureMap('network_create_request')),
    body: 'network_create_request',
    response: 'network_assigned',
  ),
  Call(
    'network.assign',
    'POST',
    '/api/v1/teams/KjkAJW/network/assign',
    (c) => c.network.assign(fixtureMap('network_create_request')),
    body: 'network_create_request',
    response: 'network_dedicated',
  ),
  Call(
    'network.unassign',
    'POST',
    '/api/v1/teams/KjkAJW/network/unassign',
    (c) => c.network.unassign(fixtureMap('network_create_request')),
    body: 'network_create_request',
    response: 'network',
  ),
  Call(
    'network.switch',
    'POST',
    '/api/v1/teams/KjkAJW/network/switch',
    (c) => c.network.switchTo(fixtureMap('network_create_request')),
    body: 'network_create_request',
    response: 'network_assigned',
  ),
  Call(
    'network.release',
    'POST',
    '/api/v1/teams/KjkAJW/network/release',
    (c) => c.network.release(fixtureMap('network_release_request')),
    body: 'network_release_request',
    response: 'network_released',
  ),
  Call(
    'sendingDomains.list',
    'GET',
    '/api/v1/teams/KjkAJW/sending_domains',
    (c) => c.sendingDomains.list(),
    response: 'sending_domain',
    list: true,
  ),
  Call('sendingDomains.get', 'GET', '/api/v1/sending_domains/HsVtYk',
      (c) => c.sendingDomains.get("HsVtYk"),
      response: 'sending_domain'),
  Call(
    'sendingDomains.create',
    'POST',
    '/api/v1/teams/KjkAJW/sending_domains',
    (c) => c.sendingDomains.create(fixtureMap('sending_domain_create_request')),
    body: 'sending_domain_create_request',
    response: 'sending_domain',
  ),
  Call(
    'sendingDomains.update',
    'PATCH',
    '/api/v1/sending_domains/HsVtYk',
    (c) => c.sendingDomains
        .update("HsVtYk", fixtureMap('sending_domain_update_request')),
    body: 'sending_domain_update_request',
    response: 'sending_domain_updated',
  ),
  Call(
      'sendingDomains.refresh',
      'POST',
      '/api/v1/sending_domains/HsVtYk/refresh',
      (c) => c.sendingDomains.refresh("HsVtYk"),
      response: 'sending_domain'),
  Call('sendingDomains.verify', 'POST', '/api/v1/sending_domains/HsVtYk/verify',
      (c) => c.sendingDomains.verify("HsVtYk"),
      response: 'sending_domain'),
  Call(
      'sendingDomains.suspend',
      'POST',
      '/api/v1/sending_domains/HsVtYk/suspend',
      (c) => c.sendingDomains.suspend("HsVtYk"),
      response: 'sending_domain_suspended'),
  Call('sendingDomains.resume', 'POST', '/api/v1/sending_domains/HsVtYk/resume',
      (c) => c.sendingDomains.resume("HsVtYk"),
      response: 'sending_domain'),
  Call(
      'sendingDomains.makePrimary',
      'POST',
      '/api/v1/sending_domains/HsVtYk/make_primary',
      (c) => c.sendingDomains.makePrimary("HsVtYk"),
      response: 'sending_domain_primary'),
  Call('sendingDomains.delete', 'DELETE', '/api/v1/sending_domains/HsVtYk',
      (c) => c.sendingDomains.delete("HsVtYk"),
      response: 'empty'),
  Call('tenants.list', 'GET', '/api/v1/teams/KjkAJW/tenants',
      (c) => c.tenants.list(),
      response: 'tenant', list: true),
  Call('tenants.get', 'GET', '/api/v1/tenants/WbLcFd',
      (c) => c.tenants.get("WbLcFd"),
      response: 'tenant'),
  Call(
    'tenants.create',
    'POST',
    '/api/v1/teams/KjkAJW/tenants',
    (c) => c.tenants.create(fixtureMap('tenant_create_request')),
    body: 'tenant_create_request',
    response: 'tenant',
  ),
  Call('tenants.delete', 'DELETE', '/api/v1/tenants/WbLcFd',
      (c) => c.tenants.delete("WbLcFd"),
      response: 'empty'),
  Call('inboxes.list', 'GET', '/api/v1/teams/KjkAJW/inboxes',
      (c) => c.inboxes.list(),
      response: 'inbox_index', list: true),
  Call('inboxes.get', 'GET', '/api/v1/inboxes/PqRzMn',
      (c) => c.inboxes.get("PqRzMn"),
      response: 'inbox'),
  Call(
    'inboxes.create',
    'POST',
    '/api/v1/teams/KjkAJW/inboxes',
    (c) => c.inboxes.create(fixtureMap('inbox_create_request')),
    body: 'inbox_create_request',
    response: 'inbox',
  ),
  Call('inboxes.verify', 'POST', '/api/v1/inboxes/PqRzMn/verify',
      (c) => c.inboxes.verify("PqRzMn"),
      response: 'inbox_index'),
  Call('inboxes.delete', 'DELETE', '/api/v1/inboxes/PqRzMn',
      (c) => c.inboxes.delete("PqRzMn"),
      response: 'inbox_index'),
  Call('messages.list', 'GET', '/api/v1/inboxes/PqRzMn/inbound_messages',
      (c) => c.messages.list("PqRzMn"),
      response: 'message', list: true),
  Call('messages.get', 'GET', '/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu',
      (c) => c.messages.get("PqRzMn", "GxTyVu"),
      response: 'message_show'),
  Call('events.listTeam', 'GET', '/api/v1/teams/KjkAJW/message_events',
      (c) => c.events.listTeam(),
      response: 'event', list: true),
  Call(
    'events.list',
    'GET',
    '/api/v1/teams/KjkAJW/clusters/NmQpXr/message_events',
    (c) => c.events.list("NmQpXr"),
    response: 'event',
    list: true,
  ),
  Call('events.get', 'GET', '/api/v1/message_events/JkLmNp',
      (c) => c.events.get("JkLmNp"),
      response: 'event'),
  Call(
    'smtpCredentials.create',
    'POST',
    '/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials',
    (c) => c.smtpCredentials
        .create("NmQpXr", fixtureMap('smtp_credential_create_request')),
    body: 'smtp_credential_create_request',
    response: 'smtp_credential_create',
  ),
  Call(
    'smtpCredentials.delete',
    'DELETE',
    '/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq',
    (c) => c.smtpCredentials.delete("NmQpXr", "RvWsXq"),
    response: 'smtp_credential_deleted',
  ),
  Call(
    'webhooks.list',
    'GET',
    '/api/v1/teams/KjkAJW/webhook_endpoints',
    (c) => c.webhooks.list(),
    response: 'webhook',
    list: true,
  ),
  Call('webhooks.get', 'GET', '/api/v1/webhook_endpoints/CdFgHj',
      (c) => c.webhooks.get("CdFgHj"),
      response: 'webhook_show'),
  Call(
    'webhooks.create',
    'POST',
    '/api/v1/teams/KjkAJW/webhook_endpoints',
    (c) => c.webhooks.create(fixtureMap('webhook_create_request')),
    body: 'webhook_create_request',
    response: 'webhook_show',
  ),
  Call(
    'webhooks.update',
    'PATCH',
    '/api/v1/webhook_endpoints/CdFgHj',
    (c) => c.webhooks.update("CdFgHj", fixtureMap('webhook_update_request')),
    body: 'webhook_update_request',
    response: 'webhook',
  ),
  Call('webhooks.delete', 'DELETE', '/api/v1/webhook_endpoints/CdFgHj',
      (c) => c.webhooks.delete("CdFgHj"),
      response: 'empty'),
  Call('templates.list', 'GET', '/api/v1/teams/KjkAJW/templates',
      (c) => c.templates.list(),
      response: 'template', list: true),
  Call('templates.get', 'GET', '/api/v1/templates/TpLmQr',
      (c) => c.templates.get("TpLmQr"),
      response: 'template'),
  Call(
    'templates.create',
    'POST',
    '/api/v1/teams/KjkAJW/templates',
    (c) => c.templates.create(fixtureMap('template_create_request')),
    body: 'template_create_request',
    response: 'template',
  ),
  Call(
    'templates.update',
    'PATCH',
    '/api/v1/templates/TpLmQr',
    (c) => c.templates.update("TpLmQr", fixtureMap('template_update_request')),
    body: 'template_update_request',
    response: 'template_updated',
  ),
  Call('templates.publish', 'POST', '/api/v1/templates/TpLmQr/publish',
      (c) => c.templates.publish("TpLmQr"),
      response: 'template'),
  Call('templates.duplicate', 'POST', '/api/v1/templates/TpLmQr/duplicate',
      (c) => c.templates.duplicate("TpLmQr"),
      response: 'template_duplicated'),
  Call('templates.delete', 'DELETE', '/api/v1/templates/TpLmQr',
      (c) => c.templates.delete("TpLmQr"),
      response: 'empty'),
  Call(
    'suppressions.list',
    'GET',
    '/api/v1/teams/KjkAJW/suppressions',
    (c) => c.suppressions.list(),
    response: 'suppression',
    list: true,
  ),
  Call(
    'suppressions.create',
    'POST',
    '/api/v1/teams/KjkAJW/suppressions',
    (c) => c.suppressions.create(fixtureMap('suppression_create_request')),
    body: 'suppression_create_request',
    response: 'suppression',
  ),
  Call(
    'suppressions.import',
    'POST',
    '/api/v1/teams/KjkAJW/suppressions/import',
    (c) => c.suppressions.import(fixtureMap('suppression_import_request')),
    body: 'suppression_import_request',
    response: 'suppression_import',
  ),
  Call('suppressions.delete', 'DELETE', '/api/v1/suppressions/YtReWq',
      (c) => c.suppressions.delete("YtReWq"),
      response: 'empty'),
  Call('firewall.get', 'GET', '/api/v1/teams/KjkAJW/firewall',
      (c) => c.firewall.get(),
      response: 'firewall'),
  Call(
    'firewall.update',
    'PATCH',
    '/api/v1/teams/KjkAJW/firewall',
    (c) => c.firewall.update(fixtureMap('firewall_update_request')),
    body: 'firewall_update_request',
    response: 'firewall',
  ),
  Call(
    'firewall.addEntry',
    'POST',
    '/api/v1/teams/KjkAJW/firewall_entries',
    (c) => c.firewall.addEntry(fixtureMap('firewall_entry_create_request')),
    body: 'firewall_entry_create_request',
    response: 'firewall_entry',
  ),
  Call('firewall.deleteEntry', 'DELETE', '/api/v1/firewall_entries/BnMkLo',
      (c) => c.firewall.deleteEntry("BnMkLo"),
      response: 'empty'),
  Call(
    'emails.sendBulk',
    'POST',
    '/api/v1/emails/bulk',
    (c) => c.emails.sendBulk(fixtureMap('bulk_send_request')),
    body: 'bulk_send_request',
    response: 'bulk_send_accepted',
  ),
  Call(
    'emails.listBulk',
    'GET',
    '/api/v1/emails/bulk',
    (c) => c.emails.listBulk(reference: 'invites-2026-11-28'),
    response: 'bulk_send_list',
    query: {'reference': 'invites-2026-11-28'},
  ),
  Call(
    'emails.listBulk without reference',
    'GET',
    '/api/v1/emails/bulk',
    (c) => c.emails.listBulk(),
    response: 'bulk_send_list',
  ),
  Call(
    'emails.getBulk',
    'GET',
    '/api/v1/emails/bulk/bLkSnD',
    (c) => c.emails.getBulk('bLkSnD'),
    response: 'bulk_send',
  ),
  Call(
    'clusters.reactivate',
    'POST',
    '/api/v1/clusters/NmQpXr/reactivate',
    (c) => c.clusters.reactivate('NmQpXr'),
    response: 'cluster_reactivated',
  ),
  Call(
    'clusters.setAutoBoost',
    'PATCH',
    '/api/v1/clusters/NmQpXr/auto_boost',
    (c) => c.clusters
        .setAutoBoost('NmQpXr', fixtureMap('cluster_auto_boost_request')),
    body: 'cluster_auto_boost_request',
    response: 'cluster_auto_boost',
  ),
  Call(
    'network.warmup',
    'POST',
    '/api/v1/teams/KjkAJW/network/warmup',
    (c) => c.network.warmup(fixtureMap('network_warmup_request')),
    body: 'network_warmup_request',
    response: 'network_warmup',
  ),
  Call(
    'ipPools.list',
    'GET',
    '/api/v1/teams/KjkAJW/ip_pools',
    (c) => c.ipPools.list(classification: 'bulk'),
    response: 'ip_pool_list',
    query: {'classification': 'bulk'},
  ),
  Call(
    'ipPools.list without classification',
    'GET',
    '/api/v1/teams/KjkAJW/ip_pools',
    (c) => c.ipPools.list(),
    response: 'ip_pool_list',
  ),
  Call(
    'ipPools.get',
    'GET',
    '/api/v1/ip_pools/PoOlIp',
    (c) => c.ipPools.get('PoOlIp'),
    response: 'ip_pool',
  ),
  Call(
    'ipPools.create',
    'POST',
    '/api/v1/teams/KjkAJW/ip_pools',
    (c) => c.ipPools.create(fixtureMap('ip_pool_create_request')),
    body: 'ip_pool_create_request',
    response: 'ip_pool_created',
  ),
  Call(
    'ipPools.update',
    'PATCH',
    '/api/v1/ip_pools/PoOlIp',
    (c) => c.ipPools.update('PoOlIp', fixtureMap('ip_pool_update_request')),
    body: 'ip_pool_update_request',
    response: 'ip_pool_updated',
  ),
  Call(
    'ipPools.delete',
    'DELETE',
    '/api/v1/ip_pools/PoOlIp',
    (c) => c.ipPools.delete('PoOlIp'),
    response: 'ip_pool_deleted',
  ),
  Call(
    'ipPools.addIp',
    'POST',
    '/api/v1/ip_pools/PoOlIp/add_ip',
    (c) => c.ipPools.addIp('PoOlIp', fixtureMap('ip_pool_add_ip_request')),
    body: 'ip_pool_add_ip_request',
    response: 'ip_pool_ip_added',
  ),
  Call(
    'ipPools.removeIp',
    'POST',
    '/api/v1/ip_pools/PoOlIp/remove_ip',
    (c) =>
        c.ipPools.removeIp('PoOlIp', fixtureMap('ip_pool_remove_ip_request')),
    body: 'ip_pool_remove_ip_request',
    response: 'ip_pool_ip_removed',
  ),
  Call(
    'ipPools.attach',
    'POST',
    '/api/v1/ip_pools/PoOlIp/attach',
    (c) => c.ipPools.attach('PoOlIp', fixtureMap('ip_pool_attach_request')),
    body: 'ip_pool_attach_request',
    response: 'ip_pool_attached',
  ),
  Call(
    'ipPools.detach',
    'POST',
    '/api/v1/ip_pools/PoOlIp/detach',
    (c) => c.ipPools.detach('PoOlIp', fixtureMap('ip_pool_attach_request')),
    body: 'ip_pool_attach_request',
    response: 'ip_pool_detached',
  ),
  Call(
    'sendingDomains.flushQueue',
    'POST',
    '/api/v1/sending_domains/HsVtYk/flush_queue',
    (c) => c.sendingDomains.flushQueue('HsVtYk'),
    response: 'sending_domain_flushed',
  ),
  Call(
    'sendingDomains.move',
    'POST',
    '/api/v1/sending_domains/HsVtYk/move',
    (c) => c.sendingDomains
        .move('HsVtYk', fixtureMap('sending_domain_move_request')),
    body: 'sending_domain_move_request',
    response: 'sending_domain_moved',
  ),
  Call(
    'sendingDomains.canISendThis',
    'POST',
    '/api/v1/sending_domains/HsVtYk/can_i_send_this',
    (c) => c.sendingDomains.canISendThis('HsVtYk'),
    response: 'can_i_send_this_started',
  ),
  Call(
    'sendingDomains.canISendThisResult',
    'GET',
    '/api/v1/sending_domains/HsVtYk/can_i_send_this',
    (c) => c.sendingDomains.canISendThisResult('HsVtYk', 'tok_cist'),
    response: 'can_i_send_this_ready',
    query: {'token': 'tok_cist'},
  ),
  Call(
    'tenants.update',
    'PATCH',
    '/api/v1/tenants/WbLcFd',
    (c) => c.tenants.update('WbLcFd', fixtureMap('tenant_update_request')),
    body: 'tenant_update_request',
    response: 'tenant_updated',
  ),
  Call(
    'tenants.suspend',
    'POST',
    '/api/v1/tenants/WbLcFd/suspend',
    (c) => c.tenants.suspend('WbLcFd'),
    response: 'tenant_suspended',
  ),
  Call(
    'tenants.resume',
    'POST',
    '/api/v1/tenants/WbLcFd/resume',
    (c) => c.tenants.resume('WbLcFd'),
    response: 'tenant_resumed',
  ),
  Call(
    'inboxes.update',
    'PATCH',
    '/api/v1/inboxes/PqRzMn',
    (c) => c.inboxes.update('PqRzMn', fixtureMap('inbox_update_request')),
    body: 'inbox_update_request',
    response: 'inbox_updated',
  ),
  Call(
    'outboundMessages.list',
    'GET',
    '/api/v1/teams/KjkAJW/outbound_messages',
    (c) => c.outboundMessages.list(q: 'receipt', before: 'OuTbMs', limit: 25),
    response: 'outbound_message_list',
    query: {'q': 'receipt', 'before': 'OuTbMs', 'limit': '25'},
  ),
  Call(
    'outboundMessages.list without filters',
    'GET',
    '/api/v1/teams/KjkAJW/outbound_messages',
    (c) => c.outboundMessages.list(),
    response: 'outbound_message_list',
  ),
  Call(
    'outboundMessages.get',
    'GET',
    '/api/v1/outbound_messages/OuTbMs',
    (c) => c.outboundMessages.get('OuTbMs'),
    response: 'outbound_message',
  ),
  Call(
    'outboundRetention.get',
    'GET',
    '/api/v1/teams/KjkAJW/outbound_retention',
    (c) => c.outboundRetention.get(),
    response: 'outbound_retention',
  ),
  Call(
    'outboundRetention.update',
    'PATCH',
    '/api/v1/teams/KjkAJW/outbound_retention',
    (c) => c.outboundRetention
        .update(fixtureMap('outbound_retention_update_request')),
    body: 'outbound_retention_update_request',
    response: 'outbound_retention_updated',
  ),
  Call(
    'dkimSigning.get',
    'GET',
    '/api/v1/teams/KjkAJW/dkim_signing',
    (c) => c.dkimSigning.get(),
    response: 'dkim_signing',
  ),
  Call(
    'dkimSigning.update',
    'PATCH',
    '/api/v1/teams/KjkAJW/dkim_signing',
    (c) => c.dkimSigning.update(fixtureMap('dkim_signing_update_request')),
    body: 'dkim_signing_update_request',
    response: 'dkim_signing_updated',
  ),
  Call(
    'recipients.get',
    'GET',
    '/api/v1/teams/KjkAJW/recipients',
    (c) => c.recipients.get('you@example.com'),
    response: 'recipient',
    query: {'email': 'you@example.com'},
  ),
  Call(
    'analytics.get',
    'GET',
    '/api/v1/teams/KjkAJW/analytics',
    (c) => c.analytics.get(
        since: '2026-11-01',
        until: '2026-11-28',
        dimension: 'domain',
        minProcessed: 100,
        compare: true,
        compareSince: '2026-10-01',
        compareUntil: '2026-10-28'),
    response: 'analytics',
    query: {
      'since': '2026-11-01',
      'until': '2026-11-28',
      'dimension': 'domain',
      'min_processed': '100',
      'compare': 'true',
      'compare_since': '2026-10-01',
      'compare_until': '2026-10-28'
    },
  ),
  Call(
    'analytics.get without filters',
    'GET',
    '/api/v1/teams/KjkAJW/analytics',
    (c) => c.analytics.get(),
    response: 'analytics',
  ),
  Call(
    'analytics.get compare false',
    'GET',
    '/api/v1/teams/KjkAJW/analytics',
    (c) => c.analytics.get(compare: false),
    response: 'analytics',
    query: {'compare': 'false'},
  ),
  Call(
    'status.get',
    'GET',
    '/api/v1/teams/KjkAJW/status',
    (c) => c.status.get(),
    response: 'status',
  ),
  Call(
    'plannedSends.list',
    'GET',
    '/api/v1/teams/KjkAJW/planned_sends',
    (c) => c.plannedSends.list(),
    response: 'planned_send_list',
  ),
  Call(
    'plannedSends.get',
    'GET',
    '/api/v1/planned_sends/PlAnSd',
    (c) => c.plannedSends.get('PlAnSd'),
    response: 'planned_send',
  ),
  Call(
    'plannedSends.create',
    'POST',
    '/api/v1/teams/KjkAJW/planned_sends',
    (c) => c.plannedSends.create(fixtureMap('planned_send_create_request')),
    body: 'planned_send_create_request',
    response: 'planned_send_created',
  ),
  Call(
    'plannedSends.cancel',
    'DELETE',
    '/api/v1/planned_sends/PlAnSd',
    (c) => c.plannedSends.cancel('PlAnSd'),
    response: 'planned_send_cancelled',
  ),
  Call(
    'supportTickets.list',
    'GET',
    '/api/v1/teams/KjkAJW/support_tickets',
    (c) => c.supportTickets.list(all: true),
    response: 'support_ticket_list',
    query: {'all': 'true'},
  ),
  Call(
    'supportTickets.list without all',
    'GET',
    '/api/v1/teams/KjkAJW/support_tickets',
    (c) => c.supportTickets.list(),
    response: 'support_ticket_list',
  ),
  Call(
    'supportTickets.get',
    'GET',
    '/api/v1/support_tickets/SuPtKt',
    (c) => c.supportTickets.get('SuPtKt'),
    response: 'support_ticket',
  ),
  Call(
    'supportTickets.create',
    'POST',
    '/api/v1/teams/KjkAJW/support_tickets',
    (c) => c.supportTickets.create(fixtureMap('support_ticket_create_request')),
    body: 'support_ticket_create_request',
    response: 'support_ticket_created',
  ),
  Call(
    'supportTickets.reply',
    'POST',
    '/api/v1/support_tickets/SuPtKt/reply',
    (c) => c.supportTickets
        .reply('SuPtKt', fixtureMap('support_ticket_reply_request')),
    body: 'support_ticket_reply_request',
    response: 'support_ticket_replied',
  ),
  Call(
    'smtpCredentials.enable',
    'POST',
    '/api/v1/teams/KjkAJW/clusters/NmQpXr/smtp_credentials/RvWsXq/enable',
    (c) => c.smtpCredentials.enable('NmQpXr', 'RvWsXq'),
    response: 'smtp_credential_enabled',
  ),
  Call(
    'webhooks.sendTest',
    'POST',
    '/api/v1/webhook_endpoints/CdFgHj/send_test',
    (c) => c.webhooks.sendTest('CdFgHj'),
    response: 'webhook_send_test',
  ),
  Call(
    'suppressions.bulkDelete',
    'POST',
    '/api/v1/teams/KjkAJW/suppressions/bulk_delete',
    (c) => c.suppressions
        .bulkDelete(fixtureMap('suppression_bulk_delete_request')),
    body: 'suppression_bulk_delete_request',
    response: 'suppression_bulk_delete',
  ),
  Call(
    'shieldSites.list',
    'GET',
    '/api/v1/teams/KjkAJW/shield_sites',
    (c) => c.shieldSites.list(),
    response: 'shield_site_list',
  ),
  Call(
    'shieldSites.get',
    'GET',
    '/api/v1/shield_sites/ShLdSt',
    (c) => c.shieldSites.get('ShLdSt'),
    response: 'shield_site',
  ),
  Call(
    'shieldSites.create',
    'POST',
    '/api/v1/teams/KjkAJW/shield_sites',
    (c) => c.shieldSites.create(fixtureMap('shield_site_create_request')),
    body: 'shield_site_create_request',
    response: 'shield_site_created',
  ),
  Call(
    'shieldSites.update',
    'PATCH',
    '/api/v1/shield_sites/ShLdSt',
    (c) => c.shieldSites
        .update('ShLdSt', fixtureMap('shield_site_update_request')),
    body: 'shield_site_update_request',
    response: 'shield_site_updated',
  ),
  Call(
    'shieldSites.rotateSecret',
    'POST',
    '/api/v1/shield_sites/ShLdSt/rotate_secret',
    (c) => c.shieldSites.rotateSecret('ShLdSt'),
    response: 'shield_site_rotated',
  ),
  Call(
    'shieldSites.delete',
    'DELETE',
    '/api/v1/shield_sites/ShLdSt',
    (c) => c.shieldSites.delete('ShLdSt'),
    response: 'empty',
  ),
];

PostShiba clientFor(http.Client httpClient,
    {String? teamId = "KjkAJW", String? baseUrl}) {
  return PostShiba('test-key',
      baseUrl: baseUrl, teamId: teamId, httpClient: httpClient);
}

void main() {
  test('Bearer header and baseUrl override', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response(jsonEncode(fixture('whoami')), 200,
          request: request);
    });

    await clientFor(
      httpClient,
      baseUrl: 'https://api.example.test',
    ).users.me();

    expect(seen!.url.origin, 'https://api.example.test');
    expect(seen!.url.path, '/api/v1/users/me');
    expect(seen!.headers['authorization'], 'Bearer test-key');
  });

  test('emails.send happy path', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response(
        jsonEncode(fixture('email_send_response')),
        200,
        request: request,
      );
    });

    final result = await clientFor(httpClient).emails.send(
          fixtureMap('email_send_request'),
        );

    expect(result, fixture('email_send_response'));
    expect(seen!.method, 'POST');
    expect(seen!.url.path, '/api/v1/emails');
    expect(jsonDecode(seen!.body), fixture('email_send_request'));
    expect(seen!.headers.containsKey('x-capsule-cluster-id'), isFalse);
  });

  test('emails.send posts a published template', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response(
        jsonEncode(fixture('email_send_template_response')),
        200,
        request: request,
      );
    });

    final result = await clientFor(httpClient).emails.send(
          fixtureMap('email_send_template_request'),
        );

    expect(result, fixture('email_send_template_response'));
    expect(seen!.method, 'POST');
    expect(seen!.url.path, '/api/v1/emails');
    expect(jsonDecode(seen!.body), fixture('email_send_template_request'));
    expect(seen!.headers.containsKey('x-capsule-cluster-id'), isFalse);
  });

  test('emails.send pins cluster', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response(
        jsonEncode(fixture('email_send_response')),
        200,
        request: request,
      );
    });

    final result = await clientFor(httpClient).emails.send(
          fixtureMap('email_send_request'),
          clusterId: "NmQpXr",
        );

    expect(result, fixture('email_send_response'));
    expect(seen!.method, 'POST');
    expect(seen!.url.path, '/api/v1/emails');
    expect(seen!.headers['x-capsule-cluster-id'], 'NmQpXr');
  });

  test('cluster send with Idempotency-Key and sandbox', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response(
        jsonEncode(fixture('email_sandbox_response')),
        200,
        request: request,
      );
    });

    final result = await clientFor(httpClient).emails.sendOnCluster(
          "NmQpXr",
          fixtureMap('email_send_request'),
          idempotencyKey: 'idem-1',
          sandbox: true,
        );

    expect(result, fixture('email_sandbox_response'));
    expect(result['queued'], false);
    expect(seen!.method, 'POST');
    expect(seen!.url.path, '/api/v1/teams/KjkAJW/clusters/NmQpXr/sends');
    expect(seen!.headers['idempotency-key'], 'idem-1');
    expect(seen!.headers['authorization'], 'Bearer test-key');
    final body = jsonDecode(seen!.body) as Map<String, dynamic>;
    expect(body['sandbox'], true);
    expect(body['from'], fixtureMap('email_send_request')['from']);
  });

  group('operations', () {
    for (final op in operations) {
      test(op.name, () async {
        http.Request? seen;
        final payload =
            op.list ? [fixture(op.response!)] : fixture(op.response!);
        final httpClient = MockClient((request) async {
          seen = request;
          return http.Response(jsonEncode(payload), 200, request: request);
        });

        final result = await op.invoke(clientFor(httpClient));

        expect(seen!.method, op.method);
        expect(seen!.url.path, op.path);
        expect(seen!.url.queryParameters, op.query ?? <String, String>{});
        expect(seen!.headers['authorization'], 'Bearer test-key');
        if (op.body != null) {
          expect(jsonDecode(seen!.body), fixture(op.body!));
        }
        expect(result, payload);
      });
    }
  });

  test('messages.downloadAttachment path', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response.bytes(
        Uint8List.fromList([1, 2, 3]),
        200,
        request: request,
      );
    });

    final bytes = await clientFor(httpClient)
        .messages
        .downloadAttachment("PqRzMn", "GxTyVu", 1);

    expect(seen!.method, 'GET');
    expect(seen!.url.path,
        '/api/v1/inboxes/PqRzMn/inbound_messages/GxTyVu/attachments/1');
    expect(bytes, [1, 2, 3]);
  });

  test('emails.sendBulk pins cluster without Idempotency-Key', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response(
        jsonEncode(fixture('bulk_send_accepted')),
        200,
        request: request,
      );
    });

    final result = await clientFor(httpClient).emails.sendBulk(
          fixtureMap('bulk_send_request'),
          clusterId: 'NmQpXr',
        );

    expect(result, fixture('bulk_send_accepted'));
    expect(seen!.method, 'POST');
    expect(seen!.url.path, '/api/v1/emails/bulk');
    expect(seen!.headers['x-capsule-cluster-id'], 'NmQpXr');
    expect(seen!.headers.containsKey('idempotency-key'), isFalse);
    expect(jsonDecode(seen!.body), fixture('bulk_send_request'));
  });

  test('emails.sendBulk omits cluster header by default', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response(
        jsonEncode(fixture('bulk_send_accepted')),
        200,
        request: request,
      );
    });

    await clientFor(httpClient).emails.sendBulk(
          fixtureMap('bulk_send_request'),
        );

    expect(seen!.headers.containsKey('x-capsule-cluster-id'), isFalse);
  });

  test('outboundMessages.raw returns the body as a string', () async {
    const rfc822 = 'From: hello@mail.example.com\r\n'
        'To: you@example.com\r\n'
        'Subject: Your receipt\r\n'
        '\r\n'
        'Thanks.\r\n';
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response(
        rfc822,
        200,
        headers: {'content-type': 'message/rfc822'},
        request: request,
      );
    });

    final raw = await clientFor(httpClient).outboundMessages.raw('OuTbMs');

    expect(seen!.method, 'GET');
    expect(seen!.url.path, '/api/v1/outbound_messages/OuTbMs/raw');
    expect(raw, rfc822);
  });

  test('outboundMessages.downloadAttachment path', () async {
    http.Request? seen;
    final httpClient = MockClient((request) async {
      seen = request;
      return http.Response.bytes(
        Uint8List.fromList([1, 2, 3]),
        200,
        request: request,
      );
    });

    final bytes = await clientFor(httpClient)
        .outboundMessages
        .downloadAttachment('OuTbMs', 1);

    expect(seen!.method, 'GET');
    expect(
      seen!.url.path,
      '/api/v1/outbound_messages/OuTbMs/attachments/1',
    );
    expect(bytes, [1, 2, 3]);
  });

  test('403 from error_403.json raises', () async {
    final httpClient = MockClient((request) async {
      return http.Response(jsonEncode(fixture('error_403')), 403,
          request: request);
    });

    try {
      await clientFor(httpClient).emails.send(fixtureMap('email_send_request'));
      fail('expected ApiException');
    } on ApiException catch (e) {
      expect(e.error, fixtureMap('error_403')['error']);
      expect(e.field, fixtureMap('error_403')['field']);
      expect(e.message, fixtureMap('error_403')['message']);
    }
  });

  test('422 from error_422.json raises', () async {
    final httpClient = MockClient((request) async {
      return http.Response(jsonEncode(fixture('error_422')), 422,
          request: request);
    });

    try {
      await clientFor(httpClient).emails.send(fixtureMap('email_send_request'));
      fail('expected ApiException');
    } on ApiException catch (e) {
      expect(e.error, fixtureMap('error_422')['error']);
      expect(e.field, fixtureMap('error_422')['field']);
      expect(e.message, fixtureMap('error_422')['message']);
    }
  });

  test('webhooks.verify accept and reject', () {
    final data = fixtureMap('webhook_verify');
    expect(
      Webhooks.verify(
        data['secret'] as String,
        data['body'] as String,
        data['signature'] as String,
        data['timestamp'] as String,
      ),
      isTrue,
    );
    expect(
      Webhooks.verify(
        data['secret'] as String,
        data['body'] as String,
        'sha256=deadbeef',
        data['timestamp'] as String,
      ),
      isFalse,
    );
  });

  test('SMTP password present on create, absent on delete', () async {
    final createClient = MockClient((request) async {
      return http.Response(
        jsonEncode(fixture('smtp_credential_create')),
        200,
        request: request,
      );
    });
    final created = await clientFor(createClient).smtpCredentials.create(
          "NmQpXr",
          fixtureMap('smtp_credential_create_request'),
        );
    expect(created['password'], 'once-only-password');

    final deleteClient = MockClient((request) async {
      return http.Response(
        jsonEncode(fixture('smtp_credential_deleted')),
        200,
        request: request,
      );
    });
    final deleted = await clientFor(deleteClient)
        .smtpCredentials
        .delete("NmQpXr", "RvWsXq");
    expect(deleted.containsKey('password'), isFalse);
  });

  test('webhook secret omitted on list and update, present on get/create',
      () async {
    final listClient = MockClient((request) async {
      return http.Response(
        jsonEncode([fixture('webhook')]),
        200,
        request: request,
      );
    });
    final listed = await clientFor(listClient).webhooks.list();
    expect(listed.single.containsKey('secret'), isFalse);

    final getClient = MockClient((request) async {
      return http.Response(
        jsonEncode(fixture('webhook_show')),
        200,
        request: request,
      );
    });
    final shown = await clientFor(getClient).webhooks.get("CdFgHj");
    expect(shown['secret'], 'hex-secret');

    final createClient = MockClient((request) async {
      return http.Response(
        jsonEncode(fixture('webhook_show')),
        200,
        request: request,
      );
    });
    final created = await clientFor(createClient).webhooks.create(
          fixtureMap('webhook_create_request'),
        );
    expect(created['secret'], 'hex-secret');

    final updateClient = MockClient((request) async {
      return http.Response(
        jsonEncode(fixture('webhook')),
        200,
        request: request,
      );
    });
    final updated = await clientFor(updateClient).webhooks.update(
          "CdFgHj",
          fixtureMap('webhook_update_request'),
        );
    expect(updated, fixture('webhook'));
    expect(updated.containsKey('secret'), isFalse);
  });

  test('missing teamId raises on a team-scoped call', () async {
    final httpClient = MockClient((request) async {
      return http.Response('{}', 200, request: request);
    });

    expect(
      () => clientFor(httpClient, teamId: null).clusters.list(),
      throwsStateError,
    );
  });
}
