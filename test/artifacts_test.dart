import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

const thread = '15d2fcb4-c0ad-49fb-aede-98e5193032ad';
const id = '0ac44531-acff-4230-9334-d2cd7a8ad64b';
const item = {
  'id': id,
  'project_id': 'p',
  'agent_id': 'a',
  'thread_id': thread,
  'name': 'doc',
  'title': 'Résumé',
  'metadata': {'type': 'HTML', 'count': 3},
  'annotations': {'label': 'Draft'},
  'description': '',
  'entrypoint': 'start.html',
  'created_at': '2026-12-01T00:00:00Z',
  'updated_at': '2026-12-01T00:00:00Z',
};

void main() {
  test('live attachment references are canonical and thread relative', () {
    expect(ArtifactReference.tryParse('artifact://$id')!.path, isNull);
    const path = "media/1 + a'!.svg";
    final ref = ArtifactReference(id, path: path).toString();
    expect(ref, "artifact://$id/media/1%20%2B%20a%27%21.svg");
    expect(ArtifactReference.tryParse(ref)!.path, path);
    for (final invalid in [
      'artifact://$id/../private',
      'artifact://$id/a%2Fb',
      'artifact://$id/x?a',
      'artifact://$id/#link',
      'https://files.test',
      'artifact://other',
    ]) {
      expect(ArtifactReference.tryParse(invalid), isNull, reason: invalid);
    }
    expect(() => artifactThreadId('tmp://$thread'), throwsArgumentError);
  });
  for (final room in [false, true]) {
    test('artifact operations and scoped files (room = $room)', () async {
      final root = 'p/${room ? 'rooms/writers/' : ''}agents/artist';
      final base = '/accounts/projects/$root/threads/$thread/artifacts';
      final calls = <String>[];
      final api = Meshagent(
        baseUrl: 'https://api.test',
        token: 'token',
        client: MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'PATCH') {
            final body = jsonDecode(request.body) as Map;
            expect(body['metadata'], {'count': 4});
            expect(body['annotations'], isEmpty);
          }
          if (path == '/config') return http.Response('{"domains":{"files":"files.test"}}', 200);
          calls.add('${request.method} $path');
          expect(request.headers['Authorization'], 'Bearer token');
          if (request.url.host == 'files.test') return http.Response('page', 200);
          if (request.method == 'DELETE') return http.Response('', 204);
          if (path.endsWith('/preview')) {
            return http.Response('{"url":"https://studio.test/artifacts/$id"}', 200);
          }
          if (path.endsWith('/frame')) {
            return http.Response(
              jsonEncode({
                'url': 'https://studio.test/artifacts/$id',
                'title': 'Doc',
                'action': 'https://$id.frame.test/.meshagent/auth',
                'ticket': 'a' * 64,
                'expires_at': '2026-12-22T12:00:00Z',
              }),
              200,
            );
          }
          if (path.endsWith('/artifacts') && request.method == 'GET') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'artifacts': [item],
                  'total': 1,
                  'can_write': true,
                  'can_delete': false,
                }),
              ),
              200,
            );
          }
          return http.Response.bytes(utf8.encode(jsonEncode(item)), 200);
        }),
      );
      addTearDown(api.close);
      final agent = room ? api.room(projectId: 'p', name: 'writers').agent('artist') : api.agent(projectId: 'p', name: 'artist');
      expect((await agent.artifacts.list()).single.title, 'Résumé');
      await expectLater(agent.artifacts.deleteAll(), throwsStateError);
      expect(agent.artifactsForThread('tmp://$thread'), isNull);
      expect(agent.artifactsForThread(null), isNull);
      expect(agent.artifactsForThread('dataset://threads/user@example.org/$thread')?.threadId, thread);
      final artifacts = agent.thread('stream://threads/$thread').artifacts;
      expect((await artifacts.create(name: 'doc')).reference().toString(), 'artifact://$id');
      final page = await artifacts.listPage();
      expect(page.total, 1);
      expect(page.canWrite, isTrue);
      expect(page.canDelete, isFalse);
      final existing = await artifacts.get(id);
      expect(existing.metadata['count'], 3);
      expect(existing.annotations['label'], 'Draft');
      await artifacts.update(id, title: 'New', metadata: {'count': 4}, annotations: {});
      expect((await artifacts.preview(id)).url.host, 'studio.test');
      final frame = await artifacts.frame(id);
      expect(frame.action.host, '$id.frame.test');
      expect(frame.url.toString(), isNot(contains(frame.ticket)));
      expect((await api.artifactFrame(id)).url, frame.url);
      expect(utf8.decode(await artifacts.files(id).download('start.html')), 'page');
      await agent.files.download('normal.txt');
      await artifacts.delete(id);
      await artifacts.deleteAll();
      expect(calls, [
        'GET /accounts/projects/$root/artifacts',
        'POST $base',
        'GET $base',
        'GET $base/$id',
        'PATCH $base/$id',
        'POST $base/$id/preview',
        'POST $base/$id/frame',
        'POST /accounts/artifacts/$id/frame',
        'GET /v1/projects/$root/threads/$thread/artifacts/$id/files/start.html',
        room ? 'GET /v1/projects/$root/files/normal.txt' : 'GET /p/agents/artist/normal.txt',
        'DELETE $base/$id',
        'DELETE $base',
      ]);
      final backend = RouteBackend(
        agent: RouteBackendTarget(name: 'artist', roomName: room ? 'writers' : null, artifactId: id),
      );
      expect(RouteBackend.fromJson(backend.toJson()).agent!.artifactId, id);
    });
  }
}
