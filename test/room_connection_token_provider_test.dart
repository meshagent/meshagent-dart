import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

RoomConnectionInfo connection(String token, {String project = 'project', String room = 'room', String url = 'ws://127.0.0.1:1'}) =>
    RoomConnectionInfo(projectId: project, roomName: room, roomUrl: Uri.parse(url), jwt: token);

void main() {
  test('uses initial token once and obtains fresh credentials for each reconnect', () async {
    var calls = 0;
    final provider = RoomConnectionTokenProvider(
      initialConnection: connection('first'),
      authorization: () async => connection('fresh-${++calls}'),
    );
    expect(await provider.getToken(), 'first');
    expect(await provider.getToken(), 'fresh-1');
    expect(await provider.getToken(), 'fresh-2');
  });

  test('does not fall back to an old token when the issuer revokes access', () async {
    final provider = RoomConnectionTokenProvider(
      initialConnection: connection('first'),
      authorization: () async => throw MeshagentException('revoked', statusCode: 403),
    );
    expect(await provider.getToken(), 'first');
    for (var attempt = 0; attempt < 2; attempt++) {
      await expectLater(provider.getToken(), throwsA(isA<MeshagentException>().having((e) => e.statusCode, 'status', 403)));
    }
  });

  for (final changed in [
    connection('new', project: 'other'),
    connection('new', room: 'other'),
    connection('new', url: 'ws://other.test'),
    connection(''),
  ]) {
    test(
      'rejects changed target or empty credentials: ${changed.projectId}/${changed.roomName}/${changed.roomUrl}/${changed.jwt}',
      () async {
        final provider = RoomConnectionTokenProvider(initialConnection: connection('first'), authorization: () async => changed);
        await provider.getToken();
        await expectLater(provider.getToken(), throwsA(isA<MeshagentException>()));
      },
    );
  }

  for (final status in [401, 403, 404, 423]) {
    test('issuer HTTP $status stops retries and preserves diagnostics', () async {
      var calls = 0;
      final api = Meshagent(
        token: 'account-token',
        baseUrl: 'https://example.test',
        client: MockClient((request) async {
          calls++;
          return http.Response('denied', status);
        }),
      );
      final provider = RoomConnectionTokenProvider(
        initialConnection: connection('first'),
        authorization: () => api.connectRoom(projectId: 'project', roomName: 'room'),
      );
      await provider.getToken();
      final room = RoomClient(
        protocolFactory: WebSocketClientProtocol.createFactory(url: connection('first').roomUrl, tokenProvider: provider),
      );
      try {
        await expectLater(
          room.start().timeout(const Duration(seconds: 2)),
          throwsA(isA<RoomServerException>().having((e) => e.statusCode, 'status', status)),
        );
        expect(calls, 1);
      } finally {
        room.dispose();
      }
    });
  }
}
