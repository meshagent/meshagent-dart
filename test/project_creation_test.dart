import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

void main() {
  test('project creation requests SSE and parses split events and heartbeats', () async {
    final client = MockClient.streaming((request, body) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/accounts/projects');
      expect(request.headers['accept'], 'text/event-stream');
      expect(request.headers['content-type'], startsWith('application/json'));
      expect(request.headers['authorization'], 'Bearer session');
      expect(jsonDecode(await body.bytesToString()), {'name': 'Demo', 'offer_code': 'WELCOME'});
      return http.StreamedResponse(
        Stream.fromIterable([
          utf8.encode('data: {"stage":"created","project":{"id":"p","owner_user_id":"me"}}\r\n\r\n'),
          utf8.encode(': keepalive\r\n\r\ndata: {"stage":"verifying'),
          utf8.encode('_access"}\r\n\r\ndata: {"stage":"ready"}\r\n\r\n'),
        ]),
        200,
        headers: {'content-type': 'text/event-stream; charset=utf-8'},
      );
    });
    final api = Meshagent(baseUrl: 'https://example.test', token: 'session', client: client);
    addTearDown(api.close);

    final events = await api.createProjectEvents('Demo', offerCode: ' WELCOME ').toList();
    expect(events.map((event) => event.stage), [
      ProjectCreationStage.created,
      ProjectCreationStage.verifyingAccess,
      ProjectCreationStage.ready,
    ]);
    expect(events.first.project, {'id': 'p', 'owner_user_id': 'me'});
  });

  test('older servers can return pending JSON without a second create request', () async {
    var creates = 0;
    final client = MockClient((request) async {
      creates++;
      return http.Response('{"id":"p","owner_user_id":"me"}', 202, headers: {'content-type': 'application/json'});
    });
    final api = Meshagent(baseUrl: 'https://example.test', client: client);
    addTearDown(api.close);

    final events = await api.createProjectEvents('Demo').toList();
    expect(events.map((event) => event.stage), [ProjectCreationStage.created, ProjectCreationStage.pending]);
    expect(creates, 1);
  });

  test('project creation preserves HTTP errors before the stream begins', () async {
    final client = MockClient((request) async => http.Response('{"error":{"code":"offer_used","message":"Offer already used"}}', 409));
    final api = Meshagent(baseUrl: 'https://example.test', client: client);
    addTearDown(api.close);

    await expectLater(
      api.createProjectEvents('Demo'),
      emitsError(
        isA<MeshagentException>()
            .having((error) => error.statusCode, 'status', 409)
            .having((error) => error.displayMessage, 'message', 'Offer already used'),
      ),
    );
  });
}
