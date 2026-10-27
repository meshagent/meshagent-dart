import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

void main() {
  test('mcpConnectorsFromRoomServices routes proxy-backed mcp endpoints', () {
    final services = [
      ServiceSpec.fromJson({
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
                'mcp': {
                  'label': 'Proxy MCP',
                  'use_proxy_secret': 'secret-123',
                  'oauth': {
                    'client_id': 'client-id',
                    'authorization_endpoint': 'https://auth.example.com/authorize',
                    'token_endpoint': 'https://auth.example.com/token',
                  },
                },
              },
            ],
          },
        ],
      }),
    ];

    final connectors = mcpConnectorsFromRoomServices(
      services: services,
      meshagentProxyConfig: const MeshagentProxyConfig(
        apiUrl: 'https://api.meshagent.test/',
        apiKey: 'ma-test-key',
        user: 'user@example.com',
      ),
    );

    final connector = connectors.single;
    final proxyUri = Uri.parse(connector.server.serverUrl!);
    expect('${proxyUri.origin}${proxyUri.path}', 'https://api.meshagent.test/proxy-request');
    expect(proxyUri.queryParameters['url'], 'https://mcp.example.com:443/mcp');
    expect(proxyUri.queryParameters['secret-id'], 'secret-123');
    expect(proxyUri.queryParameters['user'], 'user@example.com');
    expect(connector.server.headers!.map((header) => header.toJson()).toList(), [
      {'name': 'Authorization', 'value': 'Bearer ma-test-key'},
    ]);
    expect(connector.oauth, isNull);
  });
  const config = MeshagentProxyConfig(apiUrl: 'https://api.meshagent.test/', apiKey: 'account-bearer');
  ServiceSpec service(String? secret, {String url = 'https://external.example', bool oauth = false}) => ServiceSpec.fromJson({
    'version': 'v1',
    'kind': 'Service',
    'metadata': {'name': 'external'},
    'external': {'url': url},
    'ports': [
      {
        'num': 443,
        'endpoints': [
          {
            'path': '/mcp',
            'mcp': {
              'label': 'External',
              'use_proxy_secret': ?secret,
              'headers': {'X-Custom': 'explicit-header'},
              if (oauth)
                'oauth': {
                  'client_id': 'client',
                  'authorization_endpoint': 'https://auth.example/authorize',
                  'token_endpoint': 'https://auth.example/token',
                },
            },
          },
        ],
      },
    ],
  });

  for (final secret in <String?>[null, '', ' ', '\t\r\n', '\u00a0']) {
    for (final proxy in <MeshagentProxyConfig?>[null, config]) {
      test('blank secret $secret never serializes account bearer (config ${proxy != null})', () {
        final server = mcpConnectorsFromRoomServices(services: [service(secret)], meshagentProxyConfig: proxy).single.server;
        expect(server.serverUrl, 'https://external.example:443/mcp');
        expect(server.toJson()['headers'], [
          {'name': 'X-Custom', 'value': 'explicit-header'},
        ]);
        expect(server.toJsonString(), isNot(contains('account-bearer')));
      });
    }
    test('blank secret $secret preserves direct OAuth availability gate', () {
      expect(mcpConnectorsFromRoomServices(services: [service(secret, oauth: true)], meshagentProxyConfig: config), isEmpty);
    });
  }
  test('padded valid secret couples proxy URL and bearer', () {
    final connector = mcpConnectorsFromRoomServices(
      services: [service('  secret-123  ', oauth: true)],
      meshagentProxyConfig: config,
    ).single;
    final uri = Uri.parse(connector.server.serverUrl!);
    expect(uri.host, 'api.meshagent.test');
    expect(uri.path, '/proxy-request');
    expect(uri.queryParameters['secret-id'], 'secret-123');
    expect(connector.server.toJson()['headers'], [
      {'name': 'X-Custom', 'value': 'explicit-header'},
      {'name': 'Authorization', 'value': 'Bearer account-bearer'},
    ]);
    expect(connector.oauth, isNull);
  });
  test('unresolved endpoint never receives account credentials', () {
    final server = mcpConnectorsFromRoomServices(
      services: [service('secret', url: '')],
      meshagentProxyConfig: config,
    ).single.server;
    expect(server.serverUrl, isNull);
    expect(server.toJsonString(), isNot(contains('account-bearer')));
  });
  test('proxy requiring unavailable config remains hidden', () {
    expect(mcpConnectorsFromRoomServices(services: [service('secret')]), isEmpty);
  });
  test('invalid proxy config fails closed', () {
    for (final invalid in [
      const MeshagentProxyConfig(apiUrl: '', apiKey: 'account-bearer'),
      const MeshagentProxyConfig(apiUrl: 'https://api.meshagent.test', apiKey: ' '),
    ]) {
      expect(() => mcpConnectorsFromRoomServices(services: [service('secret')], meshagentProxyConfig: invalid), throwsArgumentError);
    }
  });
}
