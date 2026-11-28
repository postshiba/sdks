import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException({this.error, this.field, this.message, this.statusCode});

  final String? error;
  final String? field;
  final String? message;
  final int? statusCode;

  factory ApiException.fromResponse(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        return ApiException(
          error: decoded['error'] as String?,
          field: decoded['field'] as String?,
          message: decoded['message'] as String?,
          statusCode: response.statusCode,
        );
      }
    } catch (_) {}
    return ApiException(
      message: response.body,
      statusCode: response.statusCode,
    );
  }

  @override
  String toString() => message ?? error ?? 'ApiException';
}

class Webhooks {
  static bool verify(
    String secret,
    String payload,
    String signature,
    String timestamp,
  ) {
    var expected = signature;
    if (expected.startsWith('sha256=')) {
      expected = expected.substring(7);
    }
    final digest = Hmac(sha256, utf8.encode(secret)).convert(
      utf8.encode('$timestamp.$payload'),
    );
    return _constantTimeEquals(digest.toString(), expected);
  }

  static bool _constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    var mismatch = aBytes.length ^ bBytes.length;
    final n = aBytes.length < bBytes.length ? aBytes.length : bBytes.length;
    for (var i = 0; i < n; i++) {
      mismatch |= aBytes[i] ^ bBytes[i];
    }
    return mismatch == 0;
  }
}

class PostShiba {
  PostShiba(
    this.apiKey, {
    String? baseUrl,
    this.teamId,
    http.Client? httpClient,
  })  : baseUrl = _trimSlash(baseUrl ?? 'https://app.postshiba.com'),
        _http = httpClient ?? http.Client();

  final String apiKey;
  final String baseUrl;
  final String? teamId;
  final http.Client _http;

  late final users = Users(this);
  late final emails = Emails(this);
  late final clusters = Clusters(this);
  late final network = Network(this);
  late final sendingDomains = SendingDomains(this);
  late final tenants = Tenants(this);
  late final inboxes = Inboxes(this);
  late final messages = Messages(this);
  late final events = Events(this);
  late final smtpCredentials = SmtpCredentials(this);
  late final webhooks = WebhookEndpoints(this);
  late final templates = Templates(this);
  late final suppressions = Suppressions(this);
  late final firewall = Firewall(this);
  late final ipPools = IpPools(this);
  late final outboundMessages = OutboundMessages(this);
  late final outboundRetention = OutboundRetention(this);
  late final dkimSigning = DkimSigning(this);
  late final recipients = Recipients(this);
  late final analytics = Analytics(this);
  late final status = Status(this);
  late final plannedSends = PlannedSends(this);
  late final supportTickets = SupportTickets(this);
  late final shieldSites = ShieldSites(this);

  static String _trimSlash(String url) {
    if (url.endsWith('/')) {
      return url.substring(0, url.length - 1);
    }
    return url;
  }

  String _teamPath(String rest) {
    if (teamId == null) {
      throw StateError('teamId is required');
    }
    return '/api/v1/teams/$teamId$rest';
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Object? body,
    Map<String, String>? headers,
    Map<String, Object?>? query,
    bool bytes = false,
    bool text = false,
  }) async {
    var uri = Uri.parse('$baseUrl$path');
    final params = <String, String>{
      for (final entry in (query ?? const <String, Object?>{}).entries)
        if (entry.value != null) entry.key: '${entry.value}',
    };
    if (params.isNotEmpty) {
      uri = uri.replace(queryParameters: params);
    }
    final req = http.Request(method, uri);
    req.headers['Authorization'] = 'Bearer $apiKey';
    req.headers['Accept'] = 'application/json';
    if (headers != null) {
      req.headers.addAll(headers);
    }
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }

    final response = await http.Response.fromStream(await _http.send(req));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException.fromResponse(response);
    }
    if (bytes) {
      return response.bodyBytes;
    }
    if (text) {
      return response.body;
    }
    if (response.body.isEmpty) {
      return <String, dynamic>{};
    }
    return jsonDecode(response.body);
  }
}

Map<String, dynamic> _map(dynamic value) =>
    Map<String, dynamic>.from(value as Map);

List<dynamic> _list(dynamic value) => List<dynamic>.from(value as List);

class Users {
  Users(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> me() async {
    return _map(await _client._request('GET', '/api/v1/users/me'));
  }
}

class Emails {
  Emails(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> send(
    Map<String, dynamic> params, {
    String? clusterId,
  }) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/emails',
      body: params,
      headers: {
        if (clusterId != null) 'X-Capsule-Cluster-Id': '$clusterId',
      },
    ));
  }

  Future<Map<String, dynamic>> sendOnCluster(
    String clusterId,
    Map<String, dynamic> params, {
    String? idempotencyKey,
    bool sandbox = false,
  }) async {
    final body = Map<String, dynamic>.from(params);
    if (sandbox) {
      body['sandbox'] = true;
    }
    return _map(await _client._request(
      'POST',
      _client._teamPath('/clusters/$clusterId/sends'),
      body: body,
      headers: {
        if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
      },
    ));
  }

  Future<Map<String, dynamic>> sendBulk(
    Map<String, dynamic> params, {
    String? clusterId,
  }) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/emails/bulk',
      body: params,
      headers: {
        if (clusterId != null) 'X-Capsule-Cluster-Id': clusterId,
      },
    ));
  }

  Future<List<dynamic>> listBulk({String? reference}) async {
    return _list(await _client._request(
      'GET',
      '/api/v1/emails/bulk',
      query: {'reference': reference},
    ));
  }

  Future<Map<String, dynamic>> getBulk(String id) async {
    return _map(await _client._request('GET', '/api/v1/emails/bulk/$id'));
  }
}

class Clusters {
  Clusters(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(await _client._request('GET', _client._teamPath('/clusters')));
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/clusters/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/clusters'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/clusters/$id',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> suspend(String id) async {
    return _map(await _client._request('POST', '/api/v1/clusters/$id/suspend'));
  }

  Future<Map<String, dynamic>> resume(String id) async {
    return _map(await _client._request('POST', '/api/v1/clusters/$id/resume'));
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(await _client._request('DELETE', '/api/v1/clusters/$id'));
  }

  Future<Map<String, dynamic>> boost(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/clusters/$id/boost',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> extendBoost(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/clusters/$id/extend_boost',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> cancelBoost(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/clusters/$id/cancel_boost'),
    );
  }

  Future<Map<String, dynamic>> reactivate(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/clusters/$id/reactivate'),
    );
  }

  Future<Map<String, dynamic>> setAutoBoost(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/clusters/$id/auto_boost',
      body: params,
    ));
  }
}

class Network {
  Network(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(await _client._request('GET', _client._teamPath('/network')));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/network'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> assign(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/network/assign'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> unassign(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/network/unassign'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> switchTo(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/network/switch'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> release(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/network/release'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> warmup(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/network/warmup'),
      body: params,
    ));
  }
}

class SendingDomains {
  SendingDomains(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(
      await _client._request('GET', _client._teamPath('/sending_domains')),
    );
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/sending_domains/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/sending_domains'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/sending_domains/$id',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> refresh(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/sending_domains/$id/refresh'),
    );
  }

  Future<Map<String, dynamic>> verify(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/sending_domains/$id/verify'),
    );
  }

  Future<Map<String, dynamic>> suspend(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/sending_domains/$id/suspend'),
    );
  }

  Future<Map<String, dynamic>> resume(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/sending_domains/$id/resume'),
    );
  }

  Future<Map<String, dynamic>> makePrimary(String id) async {
    return _map(
      await _client._request(
          'POST', '/api/v1/sending_domains/$id/make_primary'),
    );
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(
        await _client._request('DELETE', '/api/v1/sending_domains/$id'));
  }

  Future<Map<String, dynamic>> flushQueue(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/sending_domains/$id/flush_queue'),
    );
  }

  Future<Map<String, dynamic>> move(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/sending_domains/$id/move',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> canISendThis(String id) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/sending_domains/$id/can_i_send_this',
    ));
  }

  Future<Map<String, dynamic>> canISendThisResult(
    String id,
    String token,
  ) async {
    return _map(await _client._request(
      'GET',
      '/api/v1/sending_domains/$id/can_i_send_this',
      query: {'token': token},
    ));
  }
}

class Tenants {
  Tenants(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(await _client._request('GET', _client._teamPath('/tenants')));
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/tenants/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/tenants'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(await _client._request('DELETE', '/api/v1/tenants/$id'));
  }

  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/tenants/$id',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> suspend(String id) async {
    return _map(await _client._request('POST', '/api/v1/tenants/$id/suspend'));
  }

  Future<Map<String, dynamic>> resume(String id) async {
    return _map(await _client._request('POST', '/api/v1/tenants/$id/resume'));
  }
}

class Inboxes {
  Inboxes(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(await _client._request('GET', _client._teamPath('/inboxes')));
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/inboxes/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/inboxes'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> verify(String id) async {
    return _map(await _client._request('POST', '/api/v1/inboxes/$id/verify'));
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(await _client._request('DELETE', '/api/v1/inboxes/$id'));
  }

  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/inboxes/$id',
      body: params,
    ));
  }
}

class Messages {
  Messages(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list(String inboxId) async {
    return _list(await _client._request(
      'GET',
      '/api/v1/inboxes/$inboxId/inbound_messages',
    ));
  }

  Future<Map<String, dynamic>> get(String inboxId, String id) async {
    return _map(await _client._request(
      'GET',
      '/api/v1/inboxes/$inboxId/inbound_messages/$id',
    ));
  }

  Future<Uint8List> downloadAttachment(
    String inboxId,
    String id,
    int index,
  ) async {
    return await _client._request(
      'GET',
      '/api/v1/inboxes/$inboxId/inbound_messages/$id/attachments/$index',
      bytes: true,
    ) as Uint8List;
  }
}

class Events {
  Events(this._client);
  final PostShiba _client;

  Future<List<dynamic>> listTeam() async {
    return _list(
      await _client._request('GET', _client._teamPath('/message_events')),
    );
  }

  Future<List<dynamic>> list(String clusterId) async {
    return _list(await _client._request(
      'GET',
      _client._teamPath('/clusters/$clusterId/message_events'),
    ));
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/message_events/$id'));
  }
}

class SmtpCredentials {
  SmtpCredentials(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> create(
    String clusterId,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/clusters/$clusterId/smtp_credentials'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> delete(String clusterId, String id) async {
    return _map(await _client._request(
      'DELETE',
      _client._teamPath('/clusters/$clusterId/smtp_credentials/$id'),
    ));
  }

  Future<Map<String, dynamic>> enable(String clusterId, String id) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/clusters/$clusterId/smtp_credentials/$id/enable'),
    ));
  }
}

class WebhookEndpoints {
  WebhookEndpoints(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(
      await _client._request('GET', _client._teamPath('/webhook_endpoints')),
    );
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/webhook_endpoints/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/webhook_endpoints'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> update(
      String id, Map<String, dynamic> params) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/webhook_endpoints/$id',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(
        await _client._request('DELETE', '/api/v1/webhook_endpoints/$id'));
  }

  Future<Map<String, dynamic>> sendTest(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/webhook_endpoints/$id/send_test'),
    );
  }
}

class Templates {
  Templates(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(
        await _client._request('GET', _client._teamPath('/templates')));
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/templates/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/templates'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/templates/$id',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> publish(String id) async {
    return _map(
        await _client._request('POST', '/api/v1/templates/$id/publish'));
  }

  Future<Map<String, dynamic>> duplicate(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/templates/$id/duplicate'),
    );
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(await _client._request('DELETE', '/api/v1/templates/$id'));
  }
}

class Suppressions {
  Suppressions(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(
      await _client._request('GET', _client._teamPath('/suppressions')),
    );
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/suppressions'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> import(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/suppressions/import'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(await _client._request('DELETE', '/api/v1/suppressions/$id'));
  }

  Future<Map<String, dynamic>> bulkDelete(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/suppressions/bulk_delete'),
      body: params,
    ));
  }
}

class Firewall {
  Firewall(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> get() async {
    return _map(await _client._request('GET', _client._teamPath('/firewall')));
  }

  Future<Map<String, dynamic>> update(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'PATCH',
      _client._teamPath('/firewall'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> addEntry(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/firewall_entries'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> deleteEntry(String id) async {
    return _map(
        await _client._request('DELETE', '/api/v1/firewall_entries/$id'));
  }
}

class IpPools {
  IpPools(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list({String? classification}) async {
    return _list(await _client._request(
      'GET',
      _client._teamPath('/ip_pools'),
      query: {'classification': classification},
    ));
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/ip_pools/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/ip_pools'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/ip_pools/$id',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(await _client._request('DELETE', '/api/v1/ip_pools/$id'));
  }

  Future<Map<String, dynamic>> addIp(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/ip_pools/$id/add_ip',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> removeIp(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/ip_pools/$id/remove_ip',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> attach(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/ip_pools/$id/attach',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> detach(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/ip_pools/$id/detach',
      body: params,
    ));
  }
}

class OutboundMessages {
  OutboundMessages(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list({String? q, String? before, int? limit}) async {
    return _list(await _client._request(
      'GET',
      _client._teamPath('/outbound_messages'),
      query: {'q': q, 'before': before, 'limit': limit},
    ));
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(
      await _client._request('GET', '/api/v1/outbound_messages/$id'),
    );
  }

  Future<String> raw(String id) async {
    return await _client._request(
      'GET',
      '/api/v1/outbound_messages/$id/raw',
      text: true,
    ) as String;
  }

  Future<Uint8List> downloadAttachment(String id, int index) async {
    return await _client._request(
      'GET',
      '/api/v1/outbound_messages/$id/attachments/$index',
      bytes: true,
    ) as Uint8List;
  }
}

class OutboundRetention {
  OutboundRetention(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> get() async {
    return _map(
      await _client._request('GET', _client._teamPath('/outbound_retention')),
    );
  }

  Future<Map<String, dynamic>> update(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'PATCH',
      _client._teamPath('/outbound_retention'),
      body: params,
    ));
  }
}

class DkimSigning {
  DkimSigning(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> get() async {
    return _map(
      await _client._request('GET', _client._teamPath('/dkim_signing')),
    );
  }

  Future<Map<String, dynamic>> update(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'PATCH',
      _client._teamPath('/dkim_signing'),
      body: params,
    ));
  }
}

class Recipients {
  Recipients(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> get(String email) async {
    return _map(await _client._request(
      'GET',
      _client._teamPath('/recipients'),
      query: {'email': email},
    ));
  }
}

class Analytics {
  Analytics(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> get({
    String? since,
    String? until,
    String? dimension,
    int? minProcessed,
    bool? compare,
    String? compareSince,
    String? compareUntil,
  }) async {
    return _map(await _client._request(
      'GET',
      _client._teamPath('/analytics'),
      query: {
        'since': since,
        'until': until,
        'dimension': dimension,
        'min_processed': minProcessed,
        'compare': compare,
        'compare_since': compareSince,
        'compare_until': compareUntil,
      },
    ));
  }
}

class Status {
  Status(this._client);
  final PostShiba _client;

  Future<Map<String, dynamic>> get() async {
    return _map(await _client._request('GET', _client._teamPath('/status')));
  }
}

class PlannedSends {
  PlannedSends(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(
      await _client._request('GET', _client._teamPath('/planned_sends')),
    );
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/planned_sends/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/planned_sends'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> cancel(String id) async {
    return _map(await _client._request('DELETE', '/api/v1/planned_sends/$id'));
  }
}

class SupportTickets {
  SupportTickets(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list({bool? all}) async {
    return _list(await _client._request(
      'GET',
      _client._teamPath('/support_tickets'),
      query: {'all': all},
    ));
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/support_tickets/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/support_tickets'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> reply(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'POST',
      '/api/v1/support_tickets/$id/reply',
      body: params,
    ));
  }
}

class ShieldSites {
  ShieldSites(this._client);
  final PostShiba _client;

  Future<List<dynamic>> list() async {
    return _list(
      await _client._request('GET', _client._teamPath('/shield_sites')),
    );
  }

  Future<Map<String, dynamic>> get(String id) async {
    return _map(await _client._request('GET', '/api/v1/shield_sites/$id'));
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> params) async {
    return _map(await _client._request(
      'POST',
      _client._teamPath('/shield_sites'),
      body: params,
    ));
  }

  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> params,
  ) async {
    return _map(await _client._request(
      'PATCH',
      '/api/v1/shield_sites/$id',
      body: params,
    ));
  }

  Future<Map<String, dynamic>> rotateSecret(String id) async {
    return _map(
      await _client._request('POST', '/api/v1/shield_sites/$id/rotate_secret'),
    );
  }

  Future<Map<String, dynamic>> delete(String id) async {
    return _map(await _client._request('DELETE', '/api/v1/shield_sites/$id'));
  }
}
