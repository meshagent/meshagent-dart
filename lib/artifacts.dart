part of 'client.dart';

final _artifactUuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

String _artifactId(String id) {
  if (!_artifactUuid.hasMatch(id)) throw ArgumentError.value(id, 'id', 'Expected a UUID');
  return id;
}

/// Extract the ID from either a persisted thread URI or its UUID.
String artifactThreadId(String value) {
  if (value.startsWith('dataset://threads/') || value.startsWith('stream://threads/')) {
    value = value.split('/').last;
  }
  return _artifactId(value);
}

String _artifactPath(String value) {
  if (value.isEmpty || value.split('/').contains('.meshagent-multipart')) throw ArgumentError('Expected an artifact file');
  return validateFilePath(value);
}

/// Live attachment. The containing message supplies the agent and thread.
class ArtifactReference {
  ArtifactReference(String id, {String? path}) : artifactId = _artifactId(id), path = path == null ? null : _artifactPath(path);
  final String artifactId;
  final String? path;

  static ArtifactReference? tryParse(String value) {
    if (!value.startsWith('artifact://')) return null;
    try {
      final uri = Uri.parse(value);
      final ref = ArtifactReference(uri.host, path: uri.path.isEmpty ? null : uri.pathSegments.join('/'));
      return ref.toString() == value ? ref : null;
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  String toString() {
    final file = path;
    if (file == null) return 'artifact://$artifactId';
    // RFC 3986 unreserved characters, matching the Python and Rust SDKs.
    final encoded = file
        .split('/')
        .map(
          (part) => Uri.encodeComponent(
            part,
          ).replaceAllMapped(RegExp("[!'()*]"), (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}'),
        )
        .join('/');
    return 'artifact://$artifactId/$encoded';
  }
}

class ThreadArtifact {
  const ThreadArtifact({
    required this.id,
    required this.projectId,
    required this.agentId,
    required this.threadId,
    required this.name,
    required this.title,
    required this.description,
    required this.entrypoint,
    required this.createdAt,
    required this.updatedAt,
    this.roomId,
    this.url,
    this.metadata = const {},
    this.annotations = const {},
  });
  final String id, projectId, agentId, threadId, name, title, description, entrypoint;
  final String? roomId;
  final Uri? url;
  final DateTime createdAt, updatedAt;
  final Map<String, Object?> metadata;
  final Map<String, String> annotations;
  factory ThreadArtifact.fromJson(Map<String, dynamic> json) => ThreadArtifact(
    id: json['id'],
    projectId: json['project_id'],
    agentId: json['agent_id'],
    threadId: json['thread_id'],
    roomId: json['room_id'],
    url: json['url'] == null ? null : Uri.parse(json['url']),
    name: json['name'],
    title: json['title'],
    description: json['description'],
    entrypoint: json['entrypoint'],
    metadata: Map.unmodifiable(json['metadata'] ?? const {}),
    annotations: Map.unmodifiable(json['annotations'] ?? const {}),
    createdAt: DateTime.parse(json['created_at']),
    updatedAt: DateTime.parse(json['updated_at']),
  );
  ArtifactReference reference({String? path}) => ArtifactReference(id, path: path);
}

class ArtifactsPage {
  const ArtifactsPage({required this.artifacts, required this.total, this.canWrite = false, this.canDelete = false});
  final List<ThreadArtifact> artifacts;
  final int total;
  final bool canWrite;
  final bool canDelete;
}

class ArtifactPreview {
  const ArtifactPreview({required this.url, this.expiresAt});
  final Uri url;
  final DateTime? expiresAt;
}

Uri _viewerUri(String value) {
  final url = Uri.parse(value);
  final local = url.host == 'localhost' || url.host.endsWith('.localhost') || url.host == '127.0.0.1';
  if (url.host.isEmpty || url.userInfo.isNotEmpty || (url.scheme != 'https' && !(url.scheme == 'http' && local))) {
    throw const FormatException('Invalid artifact viewer URL');
  }
  return url;
}

/// Only [url] is a link. Submit [ticket] once as a form POST to [action].
class ArtifactFrame {
  ArtifactFrame._(this.url, this.action, this.ticket, this.title, this.expiresAt);

  final Uri url, action;
  final String ticket, title;
  final DateTime expiresAt;

  factory ArtifactFrame.fromJson(String artifactId, Map<String, dynamic> data) {
    final action = _viewerUri(data['action']);
    final url = _viewerUri(data['url']);
    if (!action.host.startsWith('${_artifactId(artifactId)}.frame.') ||
        action.origin == url.origin ||
        action.path != '/.meshagent/auth' ||
        action.hasQuery ||
        action.hasFragment ||
        url.path != '/artifacts/$artifactId') {
      throw const FormatException('Invalid artifact frame origin');
    }
    final String ticket = data['ticket'];
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(ticket)) throw const FormatException('Invalid artifact ticket');
    return ArtifactFrame._(url, action, ticket, data['title'], DateTime.parse(data['expires_at']));
  }
}

/// Resolve an authenticated Studio link without putting the thread name in it.
extension ArtifactViewerClient on Meshagent {
  Future<ArtifactFrame> artifactFrame(String id, {String? path}) async {
    final data = await _artifactRequest(this, 'POST', Uri.parse('$baseUrl/accounts/artifacts/${_artifactId(id)}/frame'), {
      if (path != null) 'path': _artifactPath(path),
    });
    return ArtifactFrame.fromJson(id, data);
  }
}

Future<Map<String, dynamic>> _artifactRequest(Meshagent api, String method, Uri url, Map<String, dynamic>? body) async {
  final request = http.Request(method, url)..followRedirects = false;
  if (body != null) {
    request.headers['Content-Type'] = 'application/json';
    request.body = jsonEncode(body);
  }
  final response = await http.Response.fromStream(await api.httpClient.send(request));
  if (response.statusCode == 404) throw NotFoundException('Thread or artifact unavailable');
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw MeshagentException.fromResponse('Artifact request failed.', response);
  }
  if (response.statusCode == 204) return const {};
  return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
}

class ManagedAgentThreadClient {
  const ManagedAgentThreadClient._(this.artifacts);
  final ArtifactsClient artifacts;
}

class ArtifactsClient {
  const ArtifactsClient._(this._api, this.projectId, this.agentName, this.roomName, this.threadId);
  final Meshagent _api;
  final String projectId, agentName;
  final String? roomName, threadId;

  String _thread() => threadId ?? (throw StateError('Select a persisted thread to manage artifacts'));
  String get _base {
    final agent = '${_api._agentsPath(projectId, roomName)}/${_restComponent(agentName)}';
    return threadId == null ? '$agent/artifacts' : '$agent/threads/$threadId/artifacts';
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String? id,
    String suffix = '',
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    if (method != 'GET' || id != null) _thread();
    final url = Uri.parse(id == null ? _base : '$_base/${_artifactId(id)}$suffix').replace(queryParameters: query);
    return _artifactRequest(_api, method, url, body);
  }

  Future<ArtifactsPage> listPage({int count = 100, int offset = 0}) async {
    final data = await _request('GET', query: {'limit': '$count', 'offset': '$offset'});
    return ArtifactsPage(
      artifacts: (data['artifacts'] as List).map((item) => ThreadArtifact.fromJson(item)).toList(growable: false),
      total: data['total'],
      canWrite: data['can_write'] == true,
      canDelete: data['can_delete'] == true,
    );
  }

  Future<List<ThreadArtifact>> list({int count = 100, int offset = 0}) async => (await listPage(count: count, offset: offset)).artifacts;

  Future<ThreadArtifact> create({
    required String name,
    String? title,
    String description = '',
    String entrypoint = 'index.html',
    Map<String, Object?>? metadata,
    Map<String, String>? annotations,
  }) async => ThreadArtifact.fromJson(
    await _request(
      'POST',
      body: {
        'metadata': ?metadata,
        'annotations': ?annotations,
        'name': name,
        'title': ?title,
        'description': description,
        'entrypoint': _artifactPath(entrypoint),
      },
    ),
  );

  Future<ThreadArtifact> get(String id) async => ThreadArtifact.fromJson(await _request('GET', id: id));

  Future<ThreadArtifact> update(
    String id, {
    String? name,
    String? title,
    String? description,
    String? entrypoint,
    Map<String, Object?>? metadata,
    Map<String, String>? annotations,
  }) async => ThreadArtifact.fromJson(
    await _request(
      'PATCH',
      id: id,
      body: {
        'name': ?name,
        'metadata': ?metadata,
        'annotations': ?annotations,
        'title': ?title,
        'description': ?description,
        if (entrypoint != null) 'entrypoint': _artifactPath(entrypoint),
      },
    ),
  );

  Future<void> delete(String id) async {
    await _request('DELETE', id: id);
  }

  Future<void> deleteAll() async {
    await _request('DELETE');
  }

  Future<ArtifactPreview> preview(String id, {String? path}) async {
    final data = await _request('POST', id: id, suffix: '/preview', body: {if (path != null) 'path': _artifactPath(path)});
    return ArtifactPreview(url: _viewerUri(data['url']), expiresAt: data['expires_at'] == null ? null : DateTime.parse(data['expires_at']));
  }

  Future<ArtifactFrame> frame(String id, {String? path}) async {
    final data = await _request('POST', id: id, suffix: '/frame', body: {if (path != null) 'path': _artifactPath(path)});
    return ArtifactFrame.fromJson(id, data);
  }

  FilesTarget target(String id) => FilesTarget(
    projectId: projectId,
    kind: FilesTargetKind.agent,
    name: agentName,
    roomName: roomName,
    threadId: _thread(),
    artifactId: _artifactId(id),
  );
  TargetFilesClient files(String id) => _api._files.forTarget(target(id));
}
