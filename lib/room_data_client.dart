import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:async/async.dart';
import 'package:http/http.dart' as http;
import 'package:meshagent_dart_arrow/meshagent_dart_arrow.dart';
import 'package:uuid/uuid.dart';

import 'room_server_client.dart' show BinaryContent, Content, EmptyContent, JsonContent, RoomServerException;

const _arrow = 'application/vnd.apache.arrow.stream';

typedef RoomDataRequestSender = Future<http.StreamedResponse> Function(http.BaseRequest request);
typedef _Route = (String method, String suffix, String key);

class RoomDataClientFactory<T> {
  const RoomDataClientFactory(this._create);

  final T Function(String projectId, String roomName, String? participantToken) _create;

  T forRoom({required String projectId, required String roomName, String? participantToken}) =>
      _create(projectId, roomName, participantToken);
}

enum RoomDataCollection { datasets, sqlite }

const _tables = <String, _Route>{
  'inspect': ('GET', '', 'table'),
  'drop_table': ('DELETE', '', 'name'),
  'rename_table': ('POST', '/rename', 'name'),
  'add_columns': ('PUT', '/columns', 'table'),
  'drop_columns': ('POST', '/drop-columns', 'table'),
  'update': ('PATCH', '/rows', 'table'),
  'delete': ('POST', '/delete-rows', 'table'),
  'count': ('POST', '/count', 'table'),
};

const _datasets = <String, _Route>{
  ..._tables,
  'register_table': ('POST', '/register', 'name'),
  'import_storage': ('POST', '/import', 'table'),
  'export_storage': ('POST', '/export', 'table'),
  'list_versions': ('GET', '/versions', 'table'),
  'list_indexes': ('GET', '/indexes', 'table'),
  'create_index': ('POST', '/indexes', 'table'),
  'drop_index': ('DELETE', '/indexes', 'table'),
  'update_column_metadata': ('PATCH', '/columns', 'table'),
  'insert': ('POST', '/insert', 'table'),
  'merge': ('POST', '/merge', 'table'),
  'stats': ('POST', '/stats', 'table'),
  'optimize': ('POST', '/optimize', 'table'),
  'restore': ('POST', '/restore', 'table'),
};

const _databases = <String, _Route>{
  'inspect_database': ('GET', '', 'name'),
  'create_database': ('PUT', '', 'name'),
  'drop_database': ('DELETE', '', 'name'),
  'get_database_settings': ('GET', '/settings', 'name'),
  'update_database_settings': ('PATCH', '/settings', 'name'),
  'flush_database': ('POST', '/flush', 'name'),
  'list_tables': ('GET', '/tables', 'database'),
  'execute_sql_statement': ('POST', '/execute', 'database'),
  'execute_sql_batch': ('POST', '/batch', 'database'),
};

const _datasetActions = {
  'list_branches': ('GET', 'list-branches'),
  'create_branch': ('POST', 'create-branch'),
  'delete_branch': ('DELETE', 'delete-branch'),
  'open_sql_query': ('POST', 'open-query'),
  'execute_sql': ('POST', 'execute'),
  'execute_sql_statement': ('POST', 'execute-statement'),
};

class RoomDataHttpBackend {
  RoomDataHttpBackend({
    required String baseUrl,
    required String projectId,
    required String roomName,
    required this.collection,
    required RoomDataRequestSender send,
  }) : _send = send,
       _root =
           "${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/projects/${Uri.encodeComponent(projectId)}/rooms/"
           "${Uri.encodeComponent(roomName)}/${collection.name}";

  final String _root;
  final RoomDataCollection collection;
  final RoomDataRequestSender _send;
  bool get _sqlite => collection == RoomDataCollection.sqlite;

  Future<http.StreamedResponse> _request(http.BaseRequest request) async {
    request.followRedirects = false;
    final response = await _send(request);
    if (response.statusCode >= 200 && response.statusCode < 300) return response;
    final message = await response.stream.bytesToString();
    Map? error;
    try {
      final payload = jsonDecode(message);
      if (payload is Map && payload['error'] is Map) error = payload['error'] as Map;
    } on FormatException {
      // Proxies can return a plain HTTP error before the request reaches the room.
    }
    throw RoomServerException(
      error?['message']?.toString() ?? response.reasonPhrase ?? 'Room data request failed',
      statusCode: response.statusCode,
      code: error?['code'] is int ? error!['code'] as int : null,
    );
  }

  Uri _url(String path, Map<String, dynamic> query) => Uri.parse(_root + path).replace(queryParameters: query.isEmpty ? null : query);

  (Map<String, dynamic>, Map<String, dynamic>) _split(Map<String, dynamic> args) {
    final body = Map<String, dynamic>.of(args);
    final query = <String, dynamic>{};
    final namespace = body.remove('namespace');
    if (namespace is List && namespace.isNotEmpty) query['namespace'] = namespace.cast<String>();
    for (final key in ['branch', 'version', 'ignore_missing']) {
      final value = body.remove(key);
      if (value != null) query[key] = value.toString();
    }
    return (body, query);
  }

  String _segment(Map<String, dynamic> body, String name) {
    final value = body.remove(name);
    if (value is! String || value.isEmpty) throw RoomServerException('Missing room data resource $name');
    return Uri.encodeComponent(value);
  }

  String _tablePath(Map<String, dynamic> body, String key) =>
      "${_sqlite ? '/${_segment(body, 'database')}/tables' : ''}/${_segment(body, key)}";

  Future<Content> invoke(String operation, Content input) async {
    final binary = input is BinaryContent ? input : null;
    final (body, query) = _split(binary?.headers ?? (input as JsonContent).json);
    var method = 'GET';
    var path = '';
    Uint8List? raw;
    if (operation == 'close_sql_query' || operation == 'cancel_sql_query') {
      final close = operation == 'close_sql_query';
      method = close ? 'DELETE' : 'POST';
      query['action'] = close ? 'close-query' : 'cancel-query';
      query['query_id'] = body.remove('query_id') as String;
    } else if (!_sqlite && _datasetActions.containsKey(operation)) {
      final (verb, action) = _datasetActions[operation]!;
      method = verb;
      query['action'] = action;
      if (binary != null && binary.data.isNotEmpty) body['params_arrow'] = base64Encode(binary.data);
    } else if (_sqlite && (operation == 'open_sql_query' || operation == 'execute_sql')) {
      method = 'POST';
      path = "/${_segment(body, 'database')}";
      query['action'] = operation == 'open_sql_query' ? 'open-query' : 'execute';
    } else if (operation != (_sqlite ? 'list_databases' : 'list_tables')) {
      final database = _sqlite ? _databases[operation] : null;
      final route = database ?? (_sqlite ? _tables : _datasets)[operation];
      if (route == null) throw RoomServerException('${collection.name}.$operation is unavailable over HTTP');
      final (verb, suffix, key) = route;
      method = verb;
      path = (database != null ? '/${_segment(body, key)}' : _tablePath(body, key)) + suffix;
      if (operation == 'drop_index') path += "/${_segment(body, 'name')}";
      if (operation == 'update_column_metadata') path += "/${_segment(body, 'column')}";
      if (operation == 'add_columns') raw = binary?.data;
    }
    final request = http.Request(method, _url(path, query));
    if (raw != null) {
      request.headers['Content-Type'] = _arrow;
      request.bodyBytes = raw;
    } else if (method != 'GET' && method != 'DELETE') {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await _request(request);
    if (response.statusCode == 204) {
      await response.stream.drain<void>();
      return EmptyContent();
    }
    if (response.headers['content-type']?.split(';').first == _arrow) {
      final queryId = response.headers['meshagent-query-id'];
      return BinaryContent(
        data: await response.stream.toBytes(),
        headers: queryId == null ? {'kind': 'schema', 'content_type': _arrow} : {'kind': 'query', 'query_id': queryId},
      );
    }
    return JsonContent(json: (jsonDecode(await response.stream.bytesToString()) as Map).cast<String, dynamic>());
  }

  Stream<ArrowRecordBatch> streamArrow(String operation, Map<String, dynamic> args, {Uint8List? params}) async* {
    final (body, query) = _split(args);
    body.remove('kind');
    var method = 'POST';
    var path = '';
    if (operation == 'search') {
      path = "${_tablePath(body, 'table')}/search";
    } else if (operation == 'read_sql_query') {
      method = 'GET';
      query['action'] = 'read-query';
      query['query_id'] = body['query_id'] as String;
    } else if (_sqlite) {
      path = "/${_segment(body, 'database')}/query";
    } else {
      query['action'] = 'query';
      if (params != null && params.isNotEmpty) body['params_arrow'] = base64Encode(params);
    }
    final request = http.Request(method, _url(path, query));
    request.headers['Accept'] = _arrow;
    if (method == 'POST') {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await _request(request);
    if (response.headers['content-type']?.split(';').first != _arrow) {
      await response.stream.listen(null).cancel();
      throw RoomServerException('Expected an Arrow IPC response');
    }
    await for (final batch in ArrowIpcStreamReader.readBatches(response.stream)) {
      if (_sqlite || batch.length != 0) yield batch;
    }
  }

  Future<void> write(String operation, Stream<Content> contents, void Function() pull, void Function() close) async {
    final source = StreamIterator(contents);
    try {
      if (!await source.moveNext()) throw RoomServerException('Expected table upload options');
      final first = source.current;
      final args = switch (first) {
        BinaryContent(:final headers) => headers,
        JsonContent(:final json) => json,
        _ => throw RoomServerException('Expected table upload options'),
      };
      final create = operation == 'create_table';
      if (first is JsonContent && !create) {
        await _writeRows(operation, args, source, pull);
        return;
      }
      final (body, query) = _split(args);
      final path = _tablePath(body, create ? 'name' : 'table') + (create ? '' : '/$operation');
      final boundary = const Uuid().v4();
      final options = {
        for (final key in ['mode', 'metadata', 'on'])
          if (body.containsKey(key)) key: body[key],
        'format': first is BinaryContent ? 'arrow' : 'rows',
      };

      Stream<List<int>> upload() async* {
        yield* _part(boundary, 'options', 'application/json', utf8.encode(jsonEncode(options)));
        if (first is BinaryContent && first.data.isNotEmpty) yield* _part(boundary, 'schema', _arrow, first.data);
        while (true) {
          pull();
          if (!await source.moveNext()) break;
          final chunk = source.current;
          if (chunk is BinaryContent) {
            yield* _part(boundary, 'batch', _arrow, chunk.data);
          } else if (chunk is JsonContent) {
            yield* _part(boundary, 'rows', 'application/json', utf8.encode(jsonEncode(chunk.json)));
          } else {
            throw RoomServerException('Unexpected table upload data');
          }
        }
        yield utf8.encode('--$boundary--\r\n');
      }

      final request = _RoomDataStreamingRequest(create ? 'PUT' : 'POST', _url(path, query), upload());
      request.headers['Content-Type'] = 'multipart/form-data; boundary=$boundary';
      await (await _request(request)).stream.drain<void>();
    } finally {
      close();
      await source.cancel();
    }
  }

  Future<void> _writeRows(String operation, Map<String, dynamic> args, StreamIterator<Content> source, void Function() pull) async {
    final base = Map<String, dynamic>.of(args)..remove('kind');
    while (true) {
      pull();
      if (!await source.moveNext()) return;
      final chunk = source.current;
      if (chunk is! JsonContent || chunk.json['kind'] != 'rows') throw RoomServerException('Unexpected table upload data');
      final records = [
        for (final row in chunk.json['rows'] as List)
          {for (final column in row['columns'] as List) column['name'] as String: column['value']},
      ];
      await invoke(operation, JsonContent(json: {...base, 'records_json': jsonEncode(records)}));
    }
  }

  Stream<Content> watch(Map<String, dynamic> args) async* {
    final (body, query) = _split(args);
    final path = "${_tablePath(body, 'table')}/watch";
    body.remove('kind');
    final request = http.Request('POST', _url(path, query))
      ..headers['Accept'] = 'multipart/mixed'
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body);
    final response = await _request(request);
    final mime = response.headers['content-type'] ?? '';
    final boundary = RegExp(r'boundary=(?:"([^"]+)"|([^;\s]+))', caseSensitive: false).firstMatch(mime);
    if (!mime.toLowerCase().startsWith('multipart/mixed;') || boundary == null) {
      await response.stream.listen(null).cancel();
      throw RoomServerException('Expected a multipart watch response');
    }
    final delimiter = '--${boundary[1] ?? boundary[2]}';
    final source = ChunkedStreamReader<int>(response.stream);
    Future<String> line() async {
      final text = BytesBuilder(copy: false);
      while (true) {
        final next = await source.readChunk(1);
        if (next.isEmpty) throw RoomServerException('Incomplete watch response');
        if (next.single == 10) break;
        if (text.length >= 65536) throw RoomServerException('Watch header is too large');
        text.add(next);
      }
      final bytes = text.takeBytes();
      if (bytes.isEmpty || bytes.last != 13) throw RoomServerException('Invalid watch line ending');
      return utf8.decode(Uint8List.sublistView(bytes, 0, bytes.length - 1));
    }

    try {
      while (true) {
        final current = await line();
        if (current == '$delimiter--') return;
        if (current != delimiter) throw RoomServerException('Invalid watch boundary');
        final headers = <String, String>{};
        for (var header = await line(); header.isNotEmpty; header = await line()) {
          final separator = header.indexOf(':');
          if (separator < 1) throw RoomServerException('Invalid watch part header');
          headers[header.substring(0, separator).toLowerCase()] = header.substring(separator + 1).trim();
        }
        final length = int.tryParse(headers['content-length'] ?? '');
        if (length == null || length < 0) throw RoomServerException('Invalid watch part length');
        final bytes = length == 0 ? <int>[] : await source.readChunk(length);
        if (bytes.length != length || (await line()).isNotEmpty) throw RoomServerException('Invalid watch part ending');
        if (headers['content-type'] == _arrow) {
          yield BinaryContent(
            data: Uint8List.fromList(bytes),
            headers: (jsonDecode(headers['meshagent-frame'] ?? '{}') as Map).cast<String, dynamic>(),
          );
        } else if (headers['content-type'] == 'application/json') {
          final json = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, dynamic>();
          if (json['kind'] == 'error') throw RoomServerException(json['message'] as String, code: json['code'] as int?);
          yield JsonContent(json: json);
        } else {
          throw RoomServerException('Unexpected watch part type');
        }
      }
    } finally {
      await source.cancel();
    }
  }
}

Stream<List<int>> _part(String boundary, String name, String mime, List<int> data) async* {
  yield utf8.encode('--$boundary\r\nContent-Disposition: form-data; name="$name"\r\nContent-Type: $mime\r\n\r\n');
  yield data;
  yield const [13, 10];
}

class _RoomDataStreamingRequest extends http.BaseRequest {
  _RoomDataStreamingRequest(super.method, super.url, this._content);
  final Stream<List<int>> _content;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_content);
  }
}
