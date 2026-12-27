import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

void main() {
  test('toolkit service round trips and invokes over HTTP with a room token', () async {
    final service = ServiceSpec(
      metadata: ServiceMetadata(name: 'helpers'),
      toolkit: const ToolkitServiceSpec(
        allow: [],
        tools: [
          PythonToolSpec(
            allow: ['site_guest', 'site_user', 'site_owner'],
            name: 'echo',
            source: 'async def echo(args):\n    return args',
            inputSchema: {'type': 'object', 'properties': {}, 'required': [], 'additionalProperties': false},
          ),
        ],
      ),
    );
    final restored = ServiceSpec.fromJson(jsonDecode(jsonEncode(service.toJson())) as Map<String, dynamic>);
    expect(restored.toolkit?.tools.single.name, 'echo');
    expect(restored.toolkit?.allow, isEmpty);
    expect(restored.toolkit?.tools.single.allow, ['site_guest', 'site_user', 'site_owner']);
    expect(restored.toJson(), service.toJson());

    final client = Meshagent(
      baseUrl: 'http://example.test',
      token: 'account-token',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer room-token');
        expect(request.followRedirects, isFalse);
        if (request.method == 'GET') {
          expect(request.url.path, '/projects/project/rooms/room/toolkits');
          return http.Response(
            '{"toolkits":[{"name":"helpers","description":"","tools":[{"name":"echo","description":"","input_schema":{}}]}]}',
            200,
          );
        }
        expect((unpackContent(request.bodyBytes) as JsonContent).json, {'x': 1});
        if (request.url.path.endsWith('/deny')) {
          return http.Response('{"error":{"code":"permission_denied","message":"Permission denied"}}', 403);
        }
        expect(request.url.path, '/projects/project/rooms/room/toolkits/helpers/tools/echo');
        return http.Response(
          'event: result\ndata: {"content":{"type":"text","text":"result"}}\n\n'
          'event: close\ndata: {"content":{"type":"control","method":"close"}}\n\n',
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }),
    );
    addTearDown(client.close);
    final room = client.room(projectId: 'project', name: 'room', participantToken: 'room-token');
    final toolkits = await room.listToolkits();
    expect(toolkits.single.tools.single.name, 'echo');
    final toolkit = room.toolkit('helpers');
    Future<ToolCallOutput> invoke(String tool) => toolkit.invoke(tool, ToolContentInput(JsonContent(json: {'x': 1})));
    expect(((await invoke('echo') as ToolContentOutput).content as TextContent).text, 'result');
    await expectLater(
      invoke('deny'),
      throwsA(
        isA<MeshagentException>()
            .having((error) => error.statusCode, 'HTTP status', 403)
            .having((error) => error.errorCode, 'error code', 'permission_denied'),
      ),
    );
  });

  test('toolkit connections round trip external and run_as authentication', () {
    const paths = {
      'external': ToolkitConnection(baseUrl: 'https://example.test', useProxySecret: 'crm'),
      'models': ToolkitConnection.runAs(basePath: '/openai/v1/'),
    };
    final service = ToolkitServiceSpec(tools: [], connections: paths);
    final restored = ToolkitServiceSpec.fromJson(service.toJson());
    expect(restored.connections['external']?.baseUrl, 'https://example.test');
    expect(restored.connections['models']?.basePath, '/openai/v1/');
    expect(restored.toJson()['connections'], {
      'external': {'base_url': 'https://example.test', 'use_proxy_secret': 'crm'},
      'models': {'auth': 'run_as', 'base_path': '/openai/v1/'},
    });
  });

  test('agent routes expose protected files or legacy websockets and reject ports', () {
    final base = <String, dynamic>{
      'metadata': {'name': 'agent.example.test'},
      'domain': 'agent.example.test',
      'backend': {
        'agent': {'name': 'assistant'},
      },
    };
    for (final paths in [
      <Map<String, dynamic>>[],
      [
        {
          'path': '/docs',
          'targetContent': {'subpath': 'site', 'index': true, 'iap': true},
        },
      ],
    ]) {
      final spec = RouteSpec.fromJson({...base, 'paths': paths});
      expect(RouteSpec.fromJson(spec.toJson()).paths.length, paths.length);
      if (paths.isNotEmpty) {
        expect(RouteSpec.fromJson(spec.toJson()).paths.single.targetContent?.iap, isTrue);
      }
    }
    expect(
      () => RouteSpec.fromJson({
        ...base,
        'paths': [
          {'targetPort': 80},
        ],
      }),
      throwsArgumentError,
    );
    final paths = [RoutePath(targetContent: RouteContentSpec())];
    final spec = RouteSpec(
      metadata: RouteMetadata(name: 'agent.example.test'),
      domain: 'agent.example.test',
      backend: RouteBackend(agent: RouteBackendTarget(name: 'assistant')),
      paths: paths,
    );
    paths.add(RoutePath(targetPort: 80));
    expect(spec.paths, hasLength(1));
    expect(() => spec.paths.add(RoutePath(targetPort: 80)), throwsUnsupportedError);
  });

  test('service enabled state defaults true and round trips disabled', () {
    final legacy = ServiceSpec.fromJson({
      'version': 'v1',
      'kind': 'Service',
      'metadata': {'name': 'legacy'},
    });
    final disabled = ServiceSpec.fromJson({
      'version': 'v1',
      'kind': 'Service',
      'enabled': false,
      'metadata': {'name': 'paused'},
    });

    expect(legacy.enabled, isTrue);
    expect(legacy.toJson()['enabled'], isTrue);
    expect(disabled.enabled, isFalse);
    expect(disabled.copyWith(enabled: true).enabled, isTrue);
    expect(disabled.toJson()['enabled'], isFalse);
  });

  test('route content preserves website options through json', () {
    final route = RouteSpec(
      metadata: RouteMetadata(name: 'docs.example.com'),
      domain: 'docs.example.com',
      backend: RouteBackend(room: RouteBackendTarget(name: 'docs-room')),
      paths: [
        RoutePath(
          path: '/docs',
          targetContent: RouteContentSpec(
            subpath: 'sites/docs',
            notFound: '/errors/404.html',
            index: true,
            iap: true,
            cors: [
              RouteCorsRule(allowedOrigins: ['https://app.example.com'], allowedHeaders: ['Authorization'], exposeHeaders: ['ETag']),
            ],
          ),
        ),
      ],
    );

    final restored = RouteSpec.fromJson(route.toJson());

    expect(restored.paths.single.targetPort, isNull);
    expect(restored.paths.single.targetContent!.subpath, 'sites/docs');
    expect(restored.paths.single.targetContent!.notFound, '/errors/404.html');
    expect(restored.paths.single.targetContent!.index, isTrue);
    expect(restored.paths.single.targetContent!.iap, isTrue);
    expect(restored.paths.single.targetContent!.compression, 'brotli');
    expect(restored.paths.single.targetContent!.cors.single.allowedHeaders, ['Authorization']);

    final servicePath = RoutePath(targetPort: 'web', unavailable: '/errors/unavailable.html');
    expect(RoutePath.fromJson(servicePath.toJson()).unavailable, '/errors/unavailable.html');
  });

  test('token value preserves role through json', () {
    final token = TokenValue(identity: 'TravelAssistant', role: 'agent');

    final payload = token.toJson();
    final restored = TokenValue.fromJson(payload);

    expect(payload['role'], 'agent');
    expect(restored.role, 'agent');
  });

  test('secret value is id only', () {
    final secret = SecretValue.fromJson({'id': 'secret-1'});

    expect(secret.toJson(), {'id': 'secret-1'});
    expect(() => SecretValue.fromJson({'id': 'secret-1', 'name': 'secret-name'}), throwsFormatException);
    expect(
      () => EnvironmentVariable.fromJson({
        'name': 'TOKEN',
        'secret': {'id': 'secret-1', 'name': 'secret-name'},
      }),
      throwsFormatException,
    );
  });

  test('container pull_secret is id only', () {
    final container = ContainerSpec.fromJson({
      'image': 'meshagent/example',
      'pull_secret': {'id': 'pull-secret-1'},
    });

    expect(container.pullSecret!.id, 'pull-secret-1');
    expect(container.toJson()['pull_secret'], {'id': 'pull-secret-1'});
    expect(
      () => ContainerSpec.fromJson({
        'image': 'meshagent/example',
        'pull_secret': {'id': 'pull-secret-1', 'name': 'pull-secret-name'},
      }),
      throwsFormatException,
    );
  });

  test('secret value environment requires container run_as', () {
    expect(
      () => ServiceSpec.fromJson({
        'version': 'v1',
        'kind': 'Service',
        'metadata': {'name': 'secret-service'},
        'container': {
          'image': 'meshagent/example',
          'environment': [
            {
              'name': 'TOKEN',
              'secret': {'id': 'secret-1'},
            },
          ],
        },
      }),
      throwsFormatException,
    );

    final service = ServiceSpec.fromJson({
      'version': 'v1',
      'kind': 'Service',
      'metadata': {'name': 'secret-service'},
      'container': {
        'image': 'meshagent/example',
        'run_as': {
          'email': 'agent@example.com',
          'scopes': ['secrets:proxy', 'llm_proxy'],
        },
        'environment': [
          {
            'name': 'TOKEN',
            'secret': {'id': 'secret-1'},
          },
        ],
      },
    });

    expect(service.container!.runAs!.email, 'agent@example.com');
    expect(service.container!.runAs!.scopes, ['secrets:proxy', 'llm_proxy']);
    expect(service.container!.toJson()['run_as'], {
      'email': 'agent@example.com',
      'scopes': ['secrets:proxy', 'llm_proxy'],
    });
    expect(service.container!.environment.single.secret!.id, 'secret-1');
  });

  test('container run_as rejects legacy string', () {
    expect(() => ServiceRunAs.fromJson('Agent@Example.com'), throwsFormatException);
  });

  test('service spec channels roundtrip through toJson/fromJson', () {
    final service = ServiceSpec(
      metadata: ServiceMetadata(name: 'channel-service'),
      container: ContainerSpec(image: 'meshagent/example'),
      agents: [
        AgentSpec(
          name: 'agent-1',
          description: 'Handles requests',
          annotations: {'role': 'support'},
          email: EmailSpec(address: 'assistant@example.com', public: true),
          heartbeat: HeartbeatSpec(
            queue: 'assistant-scheduled-tasks',
            threadId: '/agents/assistant/threads/heartbeats/{YYYY}/{MM}/{DD}/{HH}/{mm}/heartbeat.thread',
            prompt: [
              AgentFileContent(url: 'room:///agents/assistant/heartbeat.md'),
              AgentTextContent(text: 'Review the latest support queue.'),
            ],
            minutes: 60,
          ),
          channels: ChannelsSpec(
            email: [
              EmailChannel(address: 'support@example.com', private: false, annotations: {'label': 'inbox'}),
            ],
            messaging: [
              MessagingChannel(
                prompts: [PromptTemplate(name: 'welcome', prompt: 'Hello there')],
              ),
            ],
            queue: [
              QueueChannel(
                queue: 'jobs',
                threadingMode: 'default-new',
                messageSchema: {
                  'type': 'object',
                  'properties': {
                    'task': {'type': 'string'},
                  },
                },
              ),
            ],
            toolkit: [ToolkitChannel(name: 'helper-tools')],
          ),
        ),
      ],
    );

    final payload = service.toJson();
    final restored = ServiceSpec.fromJson(payload);

    expect(restored.agents, hasLength(1));
    expect(restored.agents.single.channels, isNotNull);
    expect(restored.agents.single.email, isNotNull);
    expect(restored.agents.single.email!.address, 'assistant@example.com');
    expect(restored.agents.single.email!.public, isTrue);
    expect(restored.agents.single.heartbeat, isNotNull);
    expect(restored.agents.single.heartbeat!.queue, 'assistant-scheduled-tasks');
    expect(restored.agents.single.heartbeat!.threadId, '/agents/assistant/threads/heartbeats/{YYYY}/{MM}/{DD}/{HH}/{mm}/heartbeat.thread');
    expect(restored.agents.single.heartbeat!.minutes, 60);
    expect(restored.agents.single.heartbeat!.prompt, hasLength(2));
    expect(restored.agents.single.heartbeat!.prompt.first, isA<AgentFileContent>());
    expect((restored.agents.single.heartbeat!.prompt.first as AgentFileContent).url, 'room:///agents/assistant/heartbeat.md');
    expect(restored.agents.single.heartbeat!.prompt.last, isA<AgentTextContent>());
    expect((restored.agents.single.heartbeat!.prompt.last as AgentTextContent).text, 'Review the latest support queue.');
    expect(restored.agents.single.channels!.email, hasLength(1));
    expect(restored.agents.single.channels!.email.single.address, 'support@example.com');
    expect(restored.agents.single.channels!.email.single.private, isFalse);
    expect(
      (((payload['agents'] as List).single as Map<String, dynamic>)['channels'] as Map<String, dynamic>)['messaging'][0]['protocol'],
      'meshagent.agent-message.v1',
    );
    expect(restored.agents.single.channels!.messaging.single.protocol, 'meshagent.agent-message.v1');
    expect(restored.agents.single.channels!.messaging.single.prompts, hasLength(1));
    expect(restored.agents.single.channels!.messaging.single.prompts.single.name, 'welcome');
    expect(restored.agents.single.channels!.messaging.single.prompts.single.description, isNull);
    expect(restored.agents.single.channels!.queue.single.threadingMode, 'default-new');
    expect(restored.agents.single.channels!.queue.single.messageSchema, {
      'type': 'object',
      'properties': {
        'task': {'type': 'string'},
      },
    });
    expect(restored.agents.single.channels!.toolkit.single.name, 'helper-tools');
  });

  test('service template toServiceSpec fills and preserves agent channels', () {
    final template = ServiceTemplateSpec.fromJson({
      'version': 'v1',
      'kind': 'ServiceTemplate',
      'metadata': {'name': 'channel-template'},
      'agents': [
        {
          'name': 'helper-{role}',
          'description': 'Handles {role}',
          'annotations': {'role': '{role}'},
          'email': {'address': 'assistant+{role}@example.com'},
          'heartbeat': {
            'queue': 'assistant-scheduled-tasks-{role}',
            'thread_id': '/agents/{role}/heartbeat.thread',
            'prompt': [
              {'type': 'file', 'url': 'room:///agents/{role}/heartbeat.md'},
              {'type': 'text', 'text': 'Review the {role} queue'},
            ],
            'minutes': 60,
          },
          'channels': {
            'email': [
              {
                'address': 'support+{role}@example.com',
                'annotations': {'label': '{role}-inbox'},
              },
            ],
            'messaging': [
              {
                'prompts': [
                  {'name': 'summary-{role}', 'prompt': 'Summarize the {role} request'},
                ],
              },
            ],
            'queue': [
              {
                'queue': 'jobs-{role}',
                'threading_mode': 'default-new',
                'message_schema': {'type': 'object', 'description': 'Schema for {role}'},
              },
            ],
            'toolkit': [
              {'name': 'docs-{role}'},
            ],
          },
        },
      ],
      'container': {'image': 'meshagent/example'},
    });

    final service = template.toServiceSpec(values: const {'role': 'ops'});

    expect(service.agents, hasLength(1));
    expect(service.agents.single.channels, isNotNull);
    expect(service.agents.single.name, 'helper-ops');
    expect(service.agents.single.description, 'Handles ops');
    expect(service.agents.single.annotations['role'], 'ops');
    expect(service.agents.single.email, isNotNull);
    expect(service.agents.single.email!.address, 'assistant+ops@example.com');
    expect(service.agents.single.email!.public, isFalse);
    expect(service.agents.single.heartbeat, isNotNull);
    expect(service.agents.single.heartbeat!.queue, 'assistant-scheduled-tasks-ops');
    expect(service.agents.single.heartbeat!.threadId, '/agents/ops/heartbeat.thread');
    expect(service.agents.single.heartbeat!.minutes, 60);
    expect(service.agents.single.heartbeat!.prompt, hasLength(2));
    expect(service.agents.single.heartbeat!.prompt.first, isA<AgentFileContent>());
    expect((service.agents.single.heartbeat!.prompt.first as AgentFileContent).url, 'room:///agents/ops/heartbeat.md');
    expect(service.agents.single.heartbeat!.prompt.last, isA<AgentTextContent>());
    expect((service.agents.single.heartbeat!.prompt.last as AgentTextContent).text, 'Review the ops queue');
    expect(service.agents.single.channels!.email.single.address, 'support+ops@example.com');
    expect(service.agents.single.channels!.email.single.annotations['label'], 'ops-inbox');
    expect(service.agents.single.channels!.messaging.single.protocol, 'meshagent.agent-message.v1');
    expect(service.agents.single.channels!.messaging.single.prompts.single.name, 'summary-ops');
    expect(service.agents.single.channels!.messaging.single.prompts.single.description, isNull);
    expect(service.agents.single.channels!.messaging.single.prompts.single.prompt, 'Summarize the ops request');
    expect(service.agents.single.channels!.queue.single.queue, 'jobs-ops');
    expect(service.agents.single.channels!.queue.single.threadingMode, 'default-new');
    expect(service.agents.single.channels!.queue.single.messageSchema, {'type': 'object', 'description': 'Schema for ops'});
    expect(service.agents.single.channels!.toolkit.single.name, 'docs-ops');
  });

  test('service template storage preserves files and config mounts', () {
    final template = ServiceTemplateSpec.fromJson({
      'version': 'v1',
      'kind': 'ServiceTemplate',
      'metadata': {'name': 'storage-template'},
      'container': {
        'image': 'meshagent/example',
        'storage': {
          'files': [
            {'path': '/rules/assistant.txt', 'text': 'Follow the rules.'},
          ],
          'configs': [{}],
        },
      },
    });

    final service = template.toServiceSpec(values: const {});

    expect(service.container, isNotNull);
    expect(service.container!.storage, isNotNull);
    expect(service.container!.storage!.files, hasLength(1));
    expect(service.container!.storage!.files!.single.path, '/rules/assistant.txt');
    expect(service.container!.storage!.files!.single.text, 'Follow the rules.');
    expect(service.container!.storage!.configs, hasLength(1));
    expect(service.container!.storage!.configs!.single.path, '/var/run/meshagent');
  });

  test('service spec storage preserves config mount defaults from dynamic maps', () {
    final service = ServiceSpec.fromJson({
      'version': 'v1',
      'kind': 'Service',
      'metadata': {'name': 'storage-service'},
      'container': {
        'image': 'meshagent/example',
        'storage': {
          'configs': [{}],
        },
      },
    });

    expect(service.container, isNotNull);
    expect(service.container!.storage, isNotNull);
    expect(service.container!.storage!.configs, hasLength(1));
    expect(service.container!.storage!.configs!.single.path, '/var/run/meshagent');
  });
}
