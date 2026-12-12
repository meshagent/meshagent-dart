import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:meshagent/meshagent.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

const toolkitContentType = 'application/vnd.meshagent.tool-content';

Future<Content> toolkitHttpResult(http.StreamedResponse response) async {
  final body = await response.stream.toBytes();
  if (response.statusCode == 204) return EmptyContent();
  final mediaType = response.headers['content-type']?.split(';').first.trim().toLowerCase();
  final filename = RegExp(
    r"(?:^|;)\s*filename\*=UTF-8''([^;]+)",
    caseSensitive: false,
  ).firstMatch(response.headers['content-disposition'] ?? '')?.group(1);
  if (filename != null && mediaType != null) {
    return FileContent(name: Uri.decodeComponent(filename), mimeType: mediaType, data: body);
  }
  switch (mediaType) {
    case 'application/json':
      return JsonContent(json: jsonDecode(utf8.decode(body)) as Map<String, dynamic>);
    case 'text/plain':
      return TextContent(text: utf8.decode(body));
    case 'application/octet-stream':
      return BinaryContent(data: body);
    case 'application/linkset+json':
      final link = jsonDecode(utf8.decode(body))['linkset'][0]['item'][0] as Map<String, dynamic>;
      return LinkContent(url: link['href'] as String, name: link['title'] as String? ?? '');
    case 'application/problem+json':
      final problem = jsonDecode(utf8.decode(body)) as Map<String, dynamic>;
      return ErrorContent(text: problem['detail'] as String, code: problem['code'] as int?);
    case toolkitContentType:
      final frame = unpackMessage(body);
      return unpackContentParts(frame.header, frame.payload);
    default:
      throw const FormatException('Unexpected toolkit HTTP response media type');
  }
}

Stream<Map<String, dynamic>> jsonSseEvents(Stream<List<int>> source) async* {
  final data = StringBuffer();
  await for (final line in source.transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.startsWith('data:')) {
      data.writeln(line.substring(5).trimLeft());
      if (data.length > 4 * 1024 * 1024) throw const FormatException('SSE event is too large');
    } else if (line.isEmpty && data.isNotEmpty) {
      final frame = jsonDecode(data.toString()) as Map<String, dynamic>;
      data.clear();
      yield frame;
    }
  }
}

Stream<Message> toolkitSse(Stream<List<int>> source) =>
    jsonSseEvents(source).map((frame) => Message(frame['content'] as Map<String, dynamic>, base64Decode(frame['data'] as String? ?? '')));

Stream<Message> toolkitWebSocket(Uri url, String? token, ToolInput input) async* {
  final socket = WebSocketChannel.connect(
    url.replace(scheme: url.scheme == 'https' ? 'wss' : 'ws'),
    protocols: ['meshagent.toolkit.v1', if (token != null) 'meshagent-room.$token'],
  );
  StreamSubscription<Content>? sender;
  final receive = StreamController<Message>();
  StreamSubscription<dynamic>? receiver;
  try {
    try {
      await socket.ready;
    } on WebSocketChannelException {
      throw MeshagentException('Toolkit WebSocket connection failed', statusCode: 502, errorCode: 'transport_error');
    }
    receiver = socket.stream.listen(
      (message) {
        if (message is! List<int>) {
          receive.addError(const FormatException('Expected toolkit binary frame'));
          return;
        }
        try {
          receive.add(unpackMessage(message is Uint8List ? message : Uint8List.fromList(message)));
        } catch (error, stack) {
          receive.addError(error, stack);
        }
      },
      onError: receive.addError,
      onDone: receive.close,
    );
    switch (input) {
      case ToolContentInput(:final content):
        socket.sink.add(content.pack());
      case ToolStreamInput(:final chunks):
        socket.sink.add(ControlContent(method: 'open').pack());
        sender = chunks.listen(
          (content) => socket.sink.add(content.pack()),
          onError: receive.addError,
          onDone: () => socket.sink.add(ControlContent(method: 'close').pack()),
        );
    }
    yield* receive.stream;
  } finally {
    await sender?.cancel();
    await receiver?.cancel();
    await socket.sink.close();
  }
}

Future<ToolCallOutput> readToolkitResult(Stream<Message> messages) async {
  final frames = StreamIterator(messages);

  void checkClose(Map<String, dynamic> header) {
    if (header['type'] != 'control' || header['method'] != 'close') {
      throw MeshagentException('Toolkit returned an unexpected frame');
    }
    if (header['error'] case final Map error) {
      throw MeshagentException(
        error['message'] as String? ?? 'Toolkit invocation failed',
        statusCode: error['status'] as int?,
        errorCode: error['code'] as String?,
      );
    }
    if ((header['status_code'] ?? 1000) != 1000) throw MeshagentException('Toolkit stream failed');
  }

  Stream<Content> stream() async* {
    try {
      while (await frames.moveNext()) {
        final item = frames.current;
        if (item.header['type'] == 'control') {
          checkClose(item.header);
          return;
        }
        yield unpackContentParts(item.header, item.payload);
      }
      throw MeshagentException('Toolkit disconnected before closing its stream');
    } finally {
      await frames.cancel();
    }
  }

  var handedOff = false;
  try {
    if (!await frames.moveNext()) throw MeshagentException('Toolkit disconnected before returning a result');
    final item = frames.current;
    if (item.header['type'] == 'control') {
      if (item.header['method'] == 'open') {
        handedOff = true;
        return ToolStreamOutput(stream());
      }
      checkClose(item.header);
      throw MeshagentException('Toolkit returned no result');
    }
    if (!await frames.moveNext()) throw MeshagentException('Toolkit disconnected before completing the result');
    checkClose(frames.current.header);
    return ToolContentOutput(unpackContentParts(item.header, item.payload));
  } finally {
    if (!handedOff) await frames.cancel();
  }
}
