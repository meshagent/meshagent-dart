part of 'client.dart';

final _artifactUuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

String _artifactId(String id) {
  if (!_artifactUuid.hasMatch(id)) throw ArgumentError.value(id, 'id', 'Expected a UUID');
  return id;
}

String _artifactPath(String value) {
  if (value.isEmpty || value.split('/').contains('.meshagent-multipart')) throw ArgumentError('Expected an artifact file');
  return validateFilePath(value);
}

/// Live attachment. Resolved against the current agent and audience.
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

class Artifact {
  const Artifact({
    required this.id,
    required this.projectId,
    this.agentId,
    this.roomId,
    required this.name,
    required this.title,
    required this.description,
    required this.entrypoint,
    required this.createdAt,
    required this.updatedAt,
    required this.audience,
    required this.state,
    required this.etag,
    this.url,
    this.metadata = const {},
    this.annotations = const {},
    this.actions = const [],
  });
  final String id, projectId, name, title, description, entrypoint, state, audience, etag;
  final String? agentId, roomId;
  final Uri? url;
  final DateTime createdAt, updatedAt;
  final Map<String, Object?> metadata;
  final Map<String, String> annotations;
  final List<String> actions;

  factory Artifact.fromJson(Map<String, dynamic> json) => Artifact(
    id: json['id'],
    projectId: json['owner']['project_id'],
    agentId: json['owner']['agent_id'],
    roomId: json['owner']['room_id'],
    state: json['state'],
    audience: json['audience'],
    etag: json['etag'],
    url: json['url'] == null ? null : Uri.parse(json['url']),
    name: json['name'],
    title: json['title'],
    description: json['description'],
    entrypoint: json['entrypoint'],
    actions: List.unmodifiable(json['actions']),
    metadata: Map.unmodifiable(json['metadata'] ?? const {}),
    annotations: Map.unmodifiable(json['annotations'] ?? const {}),
    createdAt: DateTime.parse(json['created_at']),
    updatedAt: DateTime.parse(json['updated_at']),
  );
  ArtifactReference reference({String? path}) => ArtifactReference(id, path: path);
}

class ArtifactsPage {
  const ArtifactsPage({required this.artifacts, required this.actions, this.nextCursor});
  final List<Artifact> artifacts;
  final String? nextCursor;
  final List<String> actions;
  bool get canWrite => actions.contains('write');
  bool get canDelete => actions.contains('delete');
}

class ArtifactBranch {
  const ArtifactBranch({required this.name, required this.revision, required this.version});
  final String name, revision, version;
  factory ArtifactBranch.fromJson(Map<String, dynamic> data) =>
      ArtifactBranch(name: data['name'], revision: data['head']['revision'], version: data['head']['version']);
  Map<String, String> get head => {'revision': revision, 'version': version};
}

class ArtifactRevision {
  const ArtifactRevision({required this.id, required this.actor, required this.message, required this.parents, required this.createdAt});
  final String id, actor, message;
  final List<String> parents;
  final DateTime createdAt;
  factory ArtifactRevision.fromJson(Map<String, dynamic> data) => ArtifactRevision(
    id: data['id'],
    actor: data['actor'],
    message: data['message'],
    parents: List.unmodifiable(data['parents']),
    createdAt: DateTime.parse(data['created_at']),
  );
}

class ArtifactPublication {
  const ArtifactPublication({required this.etag, this.revision, this.entrypoint, this.publisher, this.publishedAt});
  final String etag;
  final String? revision, entrypoint, publisher;
  final DateTime? publishedAt;
  factory ArtifactPublication.fromJson(Map<String, dynamic> data) {
    final published = data['publication'] as Map<String, dynamic>?;
    return ArtifactPublication(
      etag: data['etag'],
      revision: published?['revision'],
      entrypoint: published?['entrypoint'],
      publisher: published?['publisher'],
      publishedAt: published == null ? null : DateTime.parse(published['published_at']),
    );
  }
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
  ArtifactFrame._(this.url, this.action, this.ticket, this.title, this.expiresAt, this.revision);

  final Uri url, action;
  final String ticket, title, revision;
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
    return ArtifactFrame._(url, action, ticket, data['title'], DateTime.parse(data['expires_at']), _artifactId(data['revision']));
  }
}

/// The owner and the caller's identity determine the visible library.
extension ArtifactViewerClient on Meshagent {
  ArtifactsClient artifacts({required String projectId}) => ArtifactsClient._(this, projectId, null, null);

  Future<ArtifactFrame> artifactFrame(String id, {String? path, String? revision}) async {
    final data = await _artifactRequest(this, 'POST', Uri.parse('$baseUrl/accounts/artifacts/${_artifactId(id)}/frame'), {
      if (path != null) 'path': _artifactPath(path),
      if (revision != null) 'revision': _artifactId(revision),
    });
    return ArtifactFrame.fromJson(id, data);
  }
}

String _branchName(String name) {
  if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$').hasMatch(name)) throw ArgumentError.value(name, 'name', 'Expected a branch name');
  return name;
}

Future<Map<String, dynamic>> _artifactRequest(
  Meshagent api,
  String method,
  Uri url,
  Map<String, dynamic>? body, {
  String? etag,
  String? requestId,
}) async {
  final request = http.Request(method, url)..followRedirects = false;
  if (method != 'GET') request.headers['Idempotency-Key'] = requestId == null ? const Uuid().v4() : _artifactId(requestId);
  if (etag != null) request.headers['If-Match'] = etag;
  if (body != null) {
    request.headers['Content-Type'] = 'application/json';
    request.body = jsonEncode(body);
  }
  final response = await http.Response.fromStream(await api.httpClient.send(request));
  if (response.statusCode == 404) throw NotFoundException('Artifact unavailable');
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw MeshagentException.fromResponse('Artifact request failed.', response);
  }
  if (response.statusCode == 204) return const {};
  final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  for (final header in response.headers.entries) {
    if (header.key.toLowerCase() == 'etag') data['etag'] = header.value;
  }
  return data;
}

class ArtifactsClient {
  const ArtifactsClient._(this._api, this.projectId, this.agentName, this.roomName);
  final Meshagent _api;
  final String projectId;
  final String? agentName, roomName;

  Uri get _base {
    final base = Uri.parse(_api.baseUrl);
    return base.replace(
      pathSegments: [
        ...base.pathSegments.where((s) => s.isNotEmpty),
        'v1',
        'projects',
        projectId,
        if (roomName != null) ...['rooms', roomName!],
        if (agentName != null) ...['agents', agentName!],
        'artifacts',
      ],
    );
  }

  Future<Map<String, dynamic>> _request(
    String method, {
    String? id,
    String suffix = '',
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? etag,
    String? requestId,
  }) async {
    final url = id == null ? _base : Uri.parse('$_base/${_artifactId(id)}$suffix');
    return _artifactRequest(
      _api,
      method,
      url.replace(queryParameters: query),
      body,
      etag: etag,
      requestId: requestId,
    );
  }

  Future<ArtifactsPage> listPage({int count = 100, String? cursor}) async {
    final data = await _request('GET', query: {'limit': '$count', 'cursor': ?cursor});
    return ArtifactsPage(
      artifacts: (data['items'] as List).map((item) => Artifact.fromJson(item)).toList(growable: false),
      nextCursor: data['next_cursor'],
      actions: List.unmodifiable(data['actions']),
    );
  }

  Future<List<Artifact>> list() async {
    final all = <Artifact>[];
    String? cursor;
    do {
      final page = await listPage(cursor: cursor);
      all.addAll(page.artifacts);
      cursor = page.nextCursor;
    } while (cursor != null);
    return all;
  }

  Future<Artifact> create({
    required String name,
    String? title,
    String description = '',
    String entrypoint = 'index.html',
    Map<String, Object?>? metadata,
    Map<String, String>? annotations,
    String? requestId,
    bool wait = true,
  }) async {
    var item = Artifact.fromJson(
      await _request(
        'POST',
        requestId: requestId,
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
    if (wait) {
      final timer = Stopwatch()..start();
      while (item.state == 'provisioning' && timer.elapsed < const Duration(minutes: 1)) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        item = await get(item.id);
      }
      if (item.state != 'ready') throw MeshagentException('Artifact ${item.id} is ${item.state}');
    }
    return item;
  }

  Future<Artifact> get(String id) async => Artifact.fromJson(await _request('GET', id: id));
  Future<Artifact> update(
    String id, {
    String? name,
    String? title,
    String? description,
    String? entrypoint,
    Map<String, Object?>? metadata,
    Map<String, String>? annotations,
    String? etag,
    String? requestId,
  }) async => Artifact.fromJson(
    await _request(
      'PATCH',
      id: id,
      etag: etag ?? (await get(id)).etag,
      requestId: requestId,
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

  Future<void> delete(String id, {String? etag, String? requestId}) async {
    await _request('DELETE', id: id, etag: etag ?? (await get(id)).etag, requestId: requestId);
  }

  Future<ArtifactPreview> preview(String id, {String? path, String? revision}) async {
    final data = await _request(
      'POST',
      id: id,
      suffix: '/preview',
      body: {if (path != null) 'path': _artifactPath(path), if (revision != null) 'revision': _artifactId(revision)},
    );
    return ArtifactPreview(url: _viewerUri(data['url']), expiresAt: data['expires_at'] == null ? null : DateTime.parse(data['expires_at']));
  }

  Future<ArtifactFrame> frame(String id, {String? path, String? revision}) async {
    final data = await _request(
      'POST',
      id: id,
      suffix: '/frames',
      body: {if (path != null) 'path': _artifactPath(path), if (revision != null) 'revision': _artifactId(revision)},
    );
    return ArtifactFrame.fromJson(id, data);
  }

  FilesTarget target(String id, {String branch = 'main'}) => _target(id, branch: _branchName(branch));
  FilesTarget _target(String id, {String? branch, String? revision}) => FilesTarget(
    projectId: projectId,
    kind: agentName != null
        ? FilesTargetKind.agent
        : roomName != null
        ? FilesTargetKind.room
        : FilesTargetKind.project,
    name: agentName ?? roomName ?? projectId,
    roomName: agentName == null ? null : roomName,
    branch: branch,
    revision: revision,
    artifactId: _artifactId(id),
  );
  TargetFilesClient files(String id, {String branch = 'main'}) => _api._files.forTarget(target(id, branch: branch));
  TargetFilesClient revisionFiles(String id, String revision) => _api._files.forTarget(_target(id, revision: _artifactId(revision)));

  Future<List<T>> _all<T>(String id, String suffix, T Function(Map<String, dynamic>) decode) async {
    String? cursor;
    final results = <T>[];
    do {
      final data = await _request('GET', id: id, suffix: suffix, query: cursor == null ? null : {'cursor': cursor});
      results.addAll((data['items'] as List).cast<Map<String, dynamic>>().map(decode));
      cursor = data['next_cursor'];
    } while (cursor != null);
    return results;
  }

  Future<List<ArtifactBranch>> branches(String id) => _all(id, '/branches', ArtifactBranch.fromJson);
  Future<ArtifactBranch> branch(String id, {String name = 'main'}) async =>
      ArtifactBranch.fromJson(await _request('GET', id: id, suffix: '/branches/${_branchName(name)}'));
  Future<ArtifactBranch> createBranch(String id, String name, String fromRevision) async => ArtifactBranch.fromJson(
    await _request('POST', id: id, suffix: '/branches', body: {'name': _branchName(name), 'from_revision': _artifactId(fromRevision)}),
  );
  Future<void> deleteBranch(String id, ArtifactBranch branch) async {
    await _request('DELETE', id: id, suffix: '/branches/${_branchName(branch.name)}', etag: '"${_artifactId(branch.version)}"');
  }

  Future<List<ArtifactRevision>> log(String id, {String branch = 'main'}) =>
      _all(id, '/branches/${_branchName(branch)}/commits', ArtifactRevision.fromJson);
  Future<List<Map<String, dynamic>>> diff(String id, String before, String after) =>
      _all(id, '/revisions/${_artifactId(before)}/diff/${_artifactId(after)}', (v) => v);
  Future<ArtifactBranch> restore(String id, ArtifactBranch base, String revision, {String? message}) async => ArtifactBranch.fromJson(
    await _request(
      'POST',
      id: id,
      suffix: '/branches/${_branchName(base.name)}/commits',
      body: {
        'base': base.head,
        'message': message ?? 'Restore $revision',
        'changes': [
          {'op': 'restore', 'revision': _artifactId(revision)},
        ],
      },
    ),
  );
  Future<ArtifactBranch> merge(String id, ArtifactBranch base, String revision, {required String message}) async => ArtifactBranch.fromJson(
    await _request(
      'POST',
      id: id,
      suffix: '/branches/${_branchName(base.name)}/merges',
      body: {'base': base.head, 'message': message, 'source_revision': _artifactId(revision)},
    ),
  );
  Future<ArtifactPublication> publication(String id) async =>
      ArtifactPublication.fromJson(await _request('GET', id: id, suffix: '/publication'));
  Future<ArtifactPublication> publish(String id, String revision, {required String entrypoint, required String etag}) async =>
      ArtifactPublication.fromJson(
        await _request(
          'PUT',
          id: id,
          suffix: '/publication',
          etag: etag,
          body: {'revision': _artifactId(revision), 'entrypoint': _artifactPath(entrypoint)},
        ),
      );
  Future<ArtifactPublication> unpublish(String id, {required String etag}) async =>
      ArtifactPublication.fromJson(await _request('DELETE', id: id, suffix: '/publication', etag: etag));
}
