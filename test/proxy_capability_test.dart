import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

ServiceSpec service({String? secretId = ' secret-1 ', Map<String, String>? headers}) => ServiceSpec.fromJson({
  'version': 'v1',
  'kind': 'Service',
  'metadata': {'name': 'external-mcp'},
  'external': {'url': 'https://mcp.example.com'},
  'ports': [
    {
      'num': 443,
      'endpoints': [
        {
          'path': '/mcp',
          'mcp': {'label': 'MCP', 'use_proxy_secret': ?secretId, 'headers': ?headers},
        },
      ],
    },
  ],
});

void main() {
  test('connector serializes only a fresh scoped credential at turn preparation', () async {
    var calls = 0;
    final connector = mcpConnectorsFromRoomServices(
      services: [
        service(headers: {'aUtHoRiZaTiOn': 'Bearer endpoint-token', 'X-Client': 'keep'}),
      ],
      meshagentProxyConfig: MeshagentProxyConfig(
        apiUrl: 'https://api.example.com',
        apiKey: 'must-never-fallback-to-account-token',
        createCapability: ({required secretId, required url}) async {
          expect(secretId, 'secret-1');
          expect(url, 'https://mcp.example.com:443/mcp');
          calls++;
          return 'msp1.scoped-$calls';
        },
      ),
    ).single;
    final selectionJson = connector.server.toJsonString();
    expect(calls, 0);
    expect(selectionJson, isNot(contains('token')));
    expect(connector.oauth, isNull);
    final first = await connector.prepareForTurn();
    final second = await connector.prepareForTurn();
    expect(calls, 2);
    expect(first.authorization, 'msp1.scoped-1');
    expect(second.authorization, 'msp1.scoped-2');
    expect(first.headers!.map((h) => h.toJson()), [
      {'name': 'X-Client', 'value': 'keep'},
    ]);
    expect(first.toJsonString(), isNot(contains('account-token')));
    expect(first.toJsonString(), isNot(contains('endpoint-token')));
    expect(connector.server.toJsonString(), selectionJson);
    expect(Uri.parse(first.serverUrl!).queryParameters['secret-id'], 'secret-1');
  });

  for (final secretId in <String?>[null, '', '  ']) {
    test('direct connector never resolves or receives account credentials ($secretId)', () async {
      final connector = mcpConnectorsFromRoomServices(
        services: [
          service(secretId: secretId, headers: {'X-Client': 'keep'}),
        ],
        meshagentProxyConfig: MeshagentProxyConfig(
          apiUrl: 'https://api.example.com',
          apiKey: 'account-token',
          createCapability: ({required secretId, required url}) async => throw StateError('must not mint'),
        ),
      ).single;
      final prepared = await connector.prepareForTurn();
      expect(prepared.serverUrl, 'https://mcp.example.com:443/mcp');
      expect(prepared.authorization, isNull);
      expect(prepared.toJsonString(), isNot(contains('account-token')));
    });
  }

  for (final fail in [false, true]) {
    test('failed or unsupported capability mint never falls back ($fail)', () async {
      final connector = mcpConnectorsFromRoomServices(
        services: [service()],
        meshagentProxyConfig: MeshagentProxyConfig(
          apiUrl: 'https://api.example.com',
          apiKey: 'account-token',
          createCapability: ({required secretId, required url}) async {
            if (fail) throw StateError('router unavailable');
            return 'account-token';
          },
        ),
      ).single;
      await expectLater(connector.prepareForTurn(), throwsStateError);
      expect(connector.server.toJsonString(), isNot(contains('account-token')));
    });
  }

  test('capabilities cannot impersonate another user', () async {
    var called = false;
    final connector = mcpConnectorsFromRoomServices(
      services: [service()],
      meshagentProxyConfig: MeshagentProxyConfig(
        apiUrl: 'https://api.example.com',
        user: 'victim@example.com',
        createCapability: ({required secretId, required url}) async {
          called = true;
          return 'msp1.scoped';
        },
      ),
    ).single;
    await expectLater(connector.prepareForTurn(), throwsStateError);
    expect(called, isFalse);
  });

  test('account bearer is sent only to the capability mint endpoint', () async {
    final client = Meshagent(
      baseUrl: 'https://api.example.com',
      token: 'account-token',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), 'https://api.example.com/accounts/users/me/secrets:proxy-capability');
        expect(request.headers['authorization'], 'Bearer account-token');
        expect(jsonDecode(request.body), {'secret_id': 'secret-1', 'url': 'https://mcp.example.com/mcp'});
        return http.Response(jsonEncode({'token': 'msp1.scoped', 'expires_at': 123}), 200);
      }),
    );
    expect(await client.createSecretProxyCapability(secretId: 'secret-1', url: 'https://mcp.example.com/mcp'), 'msp1.scoped');
  });

  for (final response in [http.Response('old router', 404), http.Response('{"token":"account-token"}', 200)]) {
    test('capability client rejects unsupported or unscoped responses ${response.statusCode}', () async {
      final client = Meshagent(baseUrl: 'https://api.example.com', token: 'account-token', client: MockClient((request) async => response));
      await expectLater(
        client.createSecretProxyCapability(secretId: 'secret-1', url: 'https://mcp.example.com/mcp'),
        throwsA(isA<MeshagentException>()),
      );
    });
  }
}
