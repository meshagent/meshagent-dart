import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

const revision = '15d2fcb4-c0ad-49fb-aede-98e5193032ad';
const id = '0ac44531-acff-4230-9334-d2cd7a8ad64b';
const item = {
  'id': id,
  'owner': {'project_id': 'p', 'agent_id': 'a'},
  'state': 'ready',
  'audience': 'participant',
  'actions': ['read', 'write', 'delete'],
  'etag': '"v1"',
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
  test('live attachment references are canonical and independent of thread selection', () {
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
  });
  for (final scope in ['p', 'p/rooms/writers', 'p/agents/artist', 'p/rooms/writers/agents/artist']) {
    test('versioned artifact access at $scope', () async {
      final base = '/v1/projects/$scope/artifacts';
      final files = '$base/$id/branches/main/files/start.html';
      final head = {
        'name': 'main',
        'head': {'revision': revision, 'version': id},
      };
      final methods = <String>[];
      final api = Meshagent(
        baseUrl: 'https://api.test',
        token: 'token',
        client: MockClient((req) async {
          expect(req.url.host, 'api.test');
          expect(req.headers['Authorization'], 'Bearer token');
          final path = req.url.path;
          expect(path, anyOf(startsWith(base), '/accounts/artifacts/$id/frame'));
          if (req.method != 'GET') expect(req.headers['Idempotency-Key'], isNotEmpty);
          methods.add('${req.method} $path');
          http.Response json(Object data) =>
              http.Response.bytes(utf8.encode(jsonEncode(data)), 200, headers: {'Content-Type': 'application/json'});
          if (path == base && req.method == 'GET') {
            return json({
              'items': [item],
              'actions': ['write', 'read', 'delete'],
            });
          }
          if (path == '$base/$id' && req.method != 'GET') {
            expect(req.headers['If-Match'], '"v1"');
            if (req.method == 'DELETE') return http.Response('', 204);
            expect(jsonDecode(req.body)['metadata'], {'count': 4});
          }
          if (path == '$base/$id/branches/main') return json(head);
          if (path == '$base/$id/branches/main/commits') {
            final body = jsonDecode(req.body);
            expect(body['base'], head['head']);
            expect(body['changes'], [
              {'op': 'restore', 'revision': revision},
            ]);
            return json(head);
          }
          if (path == '$base/$id/branches') {
            return json({
              'items': [head],
            });
          }
          if (path == '$base/$id/publication') {
            if (req.method == 'PUT') expect(req.headers['if-match'], '"p1"');
            return http.Response('{"publication":null}', 200, headers: {'ETag': '"p1"'});
          }
          if (path.endsWith('/preview')) return json({'url': 'https://studio.test/artifacts/$id'});
          if (path.endsWith('/frames') || path.endsWith('/frame')) {
            return json({
              'url': 'https://studio.test/artifacts/$id',
              'revision': revision,
              'action': 'https://$id.frame.test/.meshagent/auth',
              'ticket': 'a' * 64,
              'title': 'Résumé',
              'expires_at': '2026-12-01T00:00:00Z',
            });
          }
          if (path == files || path == '$base/$id/revisions/$revision/files/start.html') {
            if (req.method == 'PUT') {
              expect(req.headers['X-MeshAgent-If-Head'], id);
              expect(req.headers['If-Match'], '"file"');
              return http.Response('', 204);
            }
            return http.Response('page', 200);
          }
          return json(item);
        }),
      );
      addTearDown(api.close);
      final room = api.room(projectId: 'p', name: 'writers');
      final artifacts = switch (scope) {
        'p' => api.artifacts(projectId: 'p'),
        'p/rooms/writers' => room.artifacts,
        'p/agents/artist' => api.agent(projectId: 'p', name: 'artist').artifacts,
        _ => room.agent('artist').artifacts,
      };
      expect((await artifacts.create(name: 'doc')).reference().toString(), 'artifact://$id');
      final page = await artifacts.listPage();
      expect(page.canWrite && page.canDelete, isTrue);
      final a = page.artifacts.single;
      expect(a.title, 'Résumé');
      expect(a.metadata['count'], 3);
      expect(a.annotations['label'], 'Draft');
      await artifacts.update(id, metadata: {'count': 4}, etag: a.etag);
      expect((await artifacts.preview(id)).url.host, 'studio.test');
      expect((await artifacts.frame(id)).revision, revision);
      expect((await api.artifactFrame(id, revision: revision)).action.host, '$id.frame.test');
      expect(utf8.decode(await artifacts.files(id).download('start.html')), 'page');
      await artifacts.files(id).upload('start.html', utf8.encode('Updated'), ifMatch: '"file"');
      final pinned = artifacts.revisionFiles(id, revision);
      expect(utf8.decode(await pinned.download('start.html')), 'page');
      await expectLater(pinned.delete('start.html'), throwsStateError);
      await expectLater(pinned.presign('start.html'), throwsStateError);
      await artifacts.restore(id, (await artifacts.branches(id)).single, revision);
      await artifacts.publish(id, revision, entrypoint: a.entrypoint, etag: (await artifacts.publication(id)).etag);
      await artifacts.delete(id, etag: a.etag);
      expect(
        methods,
        containsAllInOrder([
          'POST $base',
          'GET $base',
          'PATCH $base/$id',
          'POST $base/$id/frames',
          'GET $files',
          'PUT $files',
          'GET $base/$id/revisions/$revision/files/start.html',
          'DELETE $base/$id',
        ]),
      );
    });
  }
}
