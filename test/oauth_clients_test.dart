import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

void main() {
  test('OAuth client service account survives serialization and omitted updates', () async {
    final requests = <http.Request>[];
    final client = Meshagent(
      baseUrl: 'http://example.test',
      token: 'test',
      client: MockClient((request) async {
        requests.add(request);
        if (request.method == 'POST') {
          return http.Response(
            jsonEncode({
              'client': {
                'client_id': 'client',
                'project_id': 'project',
                'grant_types': ['client_credentials'],
                'response_types': [],
                'redirect_uris': [],
                'scope': 'rooms:read',
                'metadata': {},
                'service_account_id': 'service',
              },
            }),
            200,
          );
        }
        return http.Response('{"ok":true}', 200);
      }),
    );
    final created = await client.createOAuthClient(
      'project',
      grantTypes: ['client_credentials'],
      responseTypes: [],
      redirectUris: [],
      scope: 'rooms:read',
      serviceAccountId: 'service',
    );
    expect(created.serviceAccountId, 'service');
    expect(OAuthClient.fromJson(created.toJson()).serviceAccountId, 'service');
    expect(jsonDecode(requests.last.body)['service_account_id'], 'service');
    await client.updateOAuthClient('project', 'client', metadata: {'name': 'Renamed'});
    expect(jsonDecode(requests.last.body), {
      'metadata': {'name': 'Renamed'},
    });
    await client.updateOAuthClient('project', 'client', serviceAccountId: 'other');
    expect(jsonDecode(requests.last.body)['service_account_id'], 'other');
    final legacy = created.toJson()..remove('service_account_id');
    expect(OAuthClient.fromJson(legacy).serviceAccountId, isNull);
  });
}
