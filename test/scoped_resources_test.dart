import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

void main() {
  test('toolkit native HTTP sends JSON and decodes inline files', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.headers['accept'], '*/*');
      expect(request.headers['content-type'], 'application/json');
      expect(jsonDecode(request.body), {'render': true});
      return http.Response.bytes(
        [1, 255],
        200,
        headers: {'content-type': 'image/png', 'content-disposition': "inline; filename*=UTF-8''r%C3%A9sum%C3%A9.png"},
      );
    });
    final api = Meshagent(baseUrl: 'https://example.test', token: 'oauth-token', client: client);
    addTearDown(api.close);
    final output = await api
        .room(name: 'room', projectId: 'p')
        .toolkit('helpers')
        .invoke('render', ToolContentInput(JsonContent(json: {'render': true})), transport: RoomToolkitTransport.http);
    final file = (output as ToolContentOutput).content as FileContent;
    expect(file.name, 'résumé.png');
    expect(file.mimeType, 'image/png');
    expect(file.data, [1, 255]);
  });

  test('toolkit rejection has the same fields before SSE or WebSocket output', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    const failure = {'status': 404, 'code': 'not_found', 'message': 'Tool not found'};
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request, protocolSelector: (protocols) => 'meshagent.toolkit.v1');
      socket.add(packMessage({'type': 'control', 'method': 'close', 'error': failure}));
      await socket.close();
    });
    final client = MockClient((request) async => http.Response(jsonEncode({'error': failure}), 404));
    final api = Meshagent(baseUrl: 'http://127.0.0.1:${server.port}', client: client);
    addTearDown(api.close);
    final toolkit = api.room(name: 'room', projectId: 'p').toolkit('helpers');
    for (final transport in RoomToolkitTransport.values) {
      await expectLater(
        toolkit.invoke('missing', ToolContentInput(JsonContent(json: {})), transport: transport),
        throwsA(
          isA<MeshagentException>()
              .having((error) => error.statusCode, 'status', 404)
              .having((error) => error.errorCode, 'code', 'not_found')
              .having((error) => error.displayMessage, 'message', 'Tool not found'),
        ),
      );
    }
  });

  test('toolkit invoke uses OAuth directly and preserves terminal errors', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/projects/p/rooms/room/toolkits/helpers/tools/run');
      expect(request.headers['authorization'], 'Bearer oauth-token');
      expect(request.headers['accept'], 'text/event-stream');
      return http.Response(
        'data: {"content":{"type":"control","method":"open"}}\n\n'
        'data: {"content":{"type":"binary"},"data":"Af8="}\n\n'
        'data: {"content":{"type":"control","method":"close","error":{"status":403,"code":"permission_denied","message":"Denied"}}}\n\n',
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });
    final api = Meshagent(baseUrl: 'https://example.test', token: 'oauth-token', client: client);
    addTearDown(api.close);

    final output = await api.room(name: 'room', projectId: 'p').toolkit('helpers').invoke('run', ToolContentInput(JsonContent(json: {})));
    expect(output, isA<ToolStreamOutput>());
    final cursor = StreamIterator((output as ToolStreamOutput).stream);
    addTearDown(cursor.cancel);
    expect(await cursor.moveNext(), isTrue);
    expect(cursor.current, isA<BinaryContent>());
    await expectLater(
      cursor.moveNext(),
      throwsA(
        isA<MeshagentException>()
            .having((error) => error.statusCode, 'status', 403)
            .having((error) => error.errorCode, 'code', 'permission_denied'),
      ),
    );
  });

  test('room and agent handles scope telemetry and routes', () async {
    final client = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer oauth-token');
      if (request.url.path == '/accounts/projects/p/rooms/room%20name/services/deployment/telemetry/logs') {
        return http.Response(
          jsonEncode({
            'logs': [
              {'message': 'invoked'},
            ],
          }),
          200,
        );
      }
      expect(request.url.path, '/accounts/projects/p/agents/assistant/routes');
      expect(request.url.queryParameters['count'], '2');
      return http.Response('{"routes":[],"total":0}', 200);
    });
    final api = Meshagent(baseUrl: 'https://example.test', token: 'oauth-token', client: client);
    addTearDown(api.close);

    final logs = await api
        .room(name: 'room name', projectId: 'p')
        .listServiceTelemetry(serviceId: 'deployment', signal: ServiceTelemetrySignal.logs);
    expect(logs.single['message'], 'invoked');
    expect(await api.agent(name: 'assistant', projectId: 'p').listRoutes(count: 2), isEmpty);
  });
}
