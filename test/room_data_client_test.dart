import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

const _arrow = 'application/vnd.apache.arrow.stream';
const _root = '/projects/p/rooms/r';

final _schema = ArrowSchema([const ArrowField(name: 'id', type: ArrowIntType(bitWidth: 32, signed: true))]);

ArrowRecordBatch _batch(int id) => ArrowRecordBatch.fromColumns(
  schema: _schema,
  columns: [
    ArrowArray(field: _schema.fields.single, values: [id]),
  ],
);

void main() {
  final endpoint = Platform.environment['MESHAGENT_ROOM_DATA_TEST_ENDPOINT'];
  for (final transport in ['http', 'protocol']) {
    test('runs the same Dart operations over $transport', skip: endpoint == null, () async {
      final url = Uri.parse(endpoint!);
      expect(url.scheme, 'http');
      expect(url.host, isIn(['localhost', '127.0.0.1', '::1']));
      final token = Platform.environment['MESHAGENT_ROOM_DATA_TEST_TOKEN']!;
      final api = Meshagent(baseUrl: endpoint, token: token);
      addTearDown(api.close);
      final room = transport == 'protocol'
          ? RoomClient(
              protocolFactory: WebSocketClientProtocol.createFactory(
                url: url.replace(scheme: 'ws', path: '/rooms/room'),
                token: token,
              ),
            )
          : null;
      if (room != null) {
        addTearDown(room.dispose);
        await room.start();
      }
      final datasets = room?.datasets ?? api.datasets.forRoom(projectId: 'project', roomName: 'room');
      final sqlite = room?.sqlite ?? api.sqlite.forRoom(projectId: 'project', roomName: 'room');
      final namespace = ['sdk-dart', transport];
      await datasets.createTableWithArrowSchema(
        name: 'events',
        namespace: namespace,
        schema: _schema,
        batches: Stream.fromIterable([_batch(1), _batch(2)]),
      );
      expect(await datasets.listTables(namespace: namespace), ['events']);
      final rows = await datasets.sql(query: 'SELECT id FROM events ORDER BY id', namespace: namespace);
      expect(rows.expand((batch) => batch.toRows()), [
        {'id': 1},
        {'id': 2},
      ]);
      final db = sqlite.database('app', namespace: namespace);
      await db.createDatabase();
      await db.executeSqlStatement(query: 'CREATE TABLE items (value INTEGER)');
      await db.executeSqlStatement(query: 'INSERT INTO items VALUES (7)');
      final query = await sqlite.openSqlQuery(database: 'app', query: 'SELECT value FROM items', namespace: namespace);
      try {
        final values = await sqlite.readSqlQuery(queryId: query.queryId).expand((batch) => batch.toRows()).toList();
        expect(values, [
          {'value': BigInt.from(7)},
        ]);
      } finally {
        await sqlite.closeSqlQuery(queryId: query.queryId);
      }
    });
  }

  test('datasets and SQLite use room scope and the configured credentials', () async {
    final calls = <http.Request>[];
    final api = Meshagent(
      baseUrl: 'https://api.test',
      token: 'oauth',
      client: MockClient((request) async {
        calls.add(request);
        return http.Response(request.url.path.endsWith('/datasets') ? '{"tables":["messages"]}' : '{"databases":["app"]}', 200);
      }),
    );
    addTearDown(api.close);
    final datasets = api.datasets.forRoom(projectId: 'p', roomName: 'r');
    final sqlite = api.sqlite.forRoom(projectId: 'p', roomName: 'r', participantToken: 'participant');
    expect(await datasets.listTables(namespace: ['team', 'reports']), ['messages']);
    expect(await sqlite.listDatabases(), ['app']);
    expect(calls.first.url.path, '$_root/datasets');
    expect(calls.first.url.queryParametersAll, {
      'namespace': ['team', 'reports'],
    });
    expect(calls.first.headers['authorization'], 'Bearer oauth');
    expect(calls.last.url.path, '$_root/sqlite');
    expect(calls.last.headers['authorization'], 'Bearer participant');
    expect(calls.every((request) => !request.followRedirects), isTrue);
  });

  for (final collection in ['datasets', 'sqlite']) {
    test('$collection returns the first batch before HTTP finishes', () async {
      final prefix = ArrowIpcStreamWriter(schema: _schema, batches: [_batch(1)]).write();
      final all = ArrowIpcStreamWriter(schema: _schema, batches: [_batch(1), _batch(2)]).write();
      final firstEnd = prefix.length - 8;
      expect(all.sublist(0, firstEnd), prefix.sublist(0, firstEnd));
      final chunks = StreamController<List<int>>();
      chunks.add(all.sublist(0, firstEnd));
      final api = Meshagent(
        baseUrl: 'https://api.test',
        token: 'oauth',
        client: MockClient.streaming((request, body) async {
          expect(request.url.path, collection == 'datasets' ? '$_root/datasets' : '$_root/sqlite/app/query');
          expect(request.headers['accept'], _arrow);
          expect(jsonDecode(await body.bytesToString())['query'], 'SELECT id');
          return http.StreamedResponse(chunks.stream, 200, headers: {'content-type': _arrow});
        }),
      );
      addTearDown(api.close);
      final rows = StreamIterator(
        collection == 'datasets'
            ? api.datasets.forRoom(projectId: 'p', roomName: 'r').sqlStream(query: 'SELECT id')
            : api.sqlite.forRoom(projectId: 'p', roomName: 'r').sqlStream(database: 'app', query: 'SELECT id'),
      );
      try {
        expect(await rows.moveNext().timeout(const Duration(seconds: 2)), isTrue);
        expect(rows.current.toRows(), [
          {'id': 1},
        ]);
        chunks.add(all.sublist(firstEnd));
        unawaited(chunks.close());
        expect(await rows.moveNext(), isTrue);
        expect(rows.current.toRows(), [
          {'id': 2},
        ]);
        expect(await rows.moveNext(), isFalse);
      } finally {
        unawaited(chunks.close());
        await rows.cancel();
      }
    });
  }

  test('Arrow uploads preserve schema and batches and watches deliver ready events', () async {
    final upload = Completer<void>();
    const payload = '{"kind":"ready","phase":"initial","version":4}';
    final events = StreamController<List<int>>();
    final part = '--events\r\nContent-Type: application/json\r\nContent-Length: ${payload.length}\r\n\r\n$payload\r\n';
    for (final byte in utf8.encode(part)) {
      events.add([byte]);
    }
    final api = Meshagent(
      baseUrl: 'https://api.test',
      token: 'oauth',
      client: MockClient.streaming((request, body) async {
        if (request.method == 'PUT') {
          expect(request.url.path, '$_root/datasets/items');
          expect(request.headers['content-type'], startsWith('multipart/form-data; boundary='));
          final data = latin1.decode(await body.toBytes());
          expect(data, contains('name="schema"'));
          expect(RegExp('name="batch"').allMatches(data), hasLength(2));
          upload.complete();
          return http.StreamedResponse(const Stream.empty(), 204);
        }
        expect(request.url.path, '$_root/datasets/items/watch');
        expect(request.headers['accept'], 'multipart/mixed');
        return http.StreamedResponse(events.stream, 200, headers: {'content-type': 'multipart/mixed; boundary=events'});
      }),
    );
    addTearDown(api.close);
    final dataset = api.datasets.forRoom(projectId: 'p', roomName: 'r');
    await dataset.createTableWithArrowSchema(name: 'items', schema: _schema, batches: Stream.fromIterable([_batch(1), _batch(2)]));
    await upload.future;
    final event = await dataset.watchTable(table: 'items').first.timeout(const Duration(seconds: 2));
    expect(event.kind, 'ready');
    expect(event.version, 4);
    await events.close();
  });
}
