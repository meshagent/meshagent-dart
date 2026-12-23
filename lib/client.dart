import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:meshagent/meshagent.dart';
import 'src/toolkit_stream.dart';
import 'file_permissions.dart' show validateFilePath;

part 'artifacts.dart';

String? _jsonString(Object? value) => value is String ? value : null;

abstract class AccessTokenProvider {
  Future<String> getToken();
}

class SimpleAccessTokenProvider implements AccessTokenProvider {
  SimpleAccessTokenProvider(this.token);

  final String token;

  @override
  Future<String> getToken() async => token;
}

/// Uses the initial authorization once, then reauthorizes every reconnect.
/// The issuer must use a live account/session or another authorized credential.
class RoomConnectionTokenProvider implements AccessTokenProvider {
  RoomConnectionTokenProvider({required RoomConnectionInfo initialConnection, required this.authorization})
    : _initialConnection = initialConnection,
      _projectId = initialConnection.projectId,
      _roomName = initialConnection.roomName,
      _roomUrl = initialConnection.roomUrl;

  RoomConnectionInfo? _initialConnection;
  final String _projectId;
  final String _roomName;
  final Uri _roomUrl;
  final Future<RoomConnectionInfo> Function() authorization;

  @override
  Future<String> getToken() async {
    final initial = _initialConnection;
    _initialConnection = null;
    final connection = initial ?? await authorization();
    if (connection.projectId != _projectId || connection.roomName != _roomName || connection.roomUrl != _roomUrl) {
      throw MeshagentException('Room authorization target changed; create a new room connection.', statusCode: 400);
    }
    if (connection.jwt.trim().isEmpty) {
      throw MeshagentException('Room authorization returned an empty token.', statusCode: 401);
    }
    return connection.jwt;
  }
}

class _TokenProviderClient extends http.BaseClient {
  _TokenProviderClient(this._inner, this.tokenProvider, {this.consistency, this.ownsInner = true});

  final http.Client _inner;
  final AccessTokenProvider tokenProvider;
  final MeshagentConsistency? consistency;
  final bool ownsInner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async => sendWithToken(request, await tokenProvider.getToken());

  Future<http.StreamedResponse> sendWithToken(http.BaseRequest request, String token) {
    request.headers['Authorization'] = 'Bearer $token';
    request.headers.putIfAbsent('Accept', () => 'application/json');
    if (consistency case final preference?) request.headers.putIfAbsent('Consistency', () => preference.name);

    if (!request.headers.containsKey('Content-Type')) {
      request.headers['Content-Type'] = 'application/json';
    }

    return _inner.send(request);
  }

  Future<http.StreamedResponse> sendWithoutToken(http.BaseRequest request) => _inner.send(request);

  @override
  void close() {
    if (ownsInner) _inner.close();
  }
}

class _ParsedErrorResponse {
  const _ParsedErrorResponse({this.code, this.message});

  final String? code;
  final String? message;
}

_ParsedErrorResponse _parseErrorResponseBody(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) {
      final error = decoded['error'];
      if (error is Map<String, dynamic>) {
        return _ParsedErrorResponse(code: error['code'] as String?, message: error['message'] as String?);
      }
      return _ParsedErrorResponse(code: decoded['code'] as String?, message: decoded['message'] as String?);
    }
  } catch (_) {
    // Fall through to the generic message below.
  }
  return const _ParsedErrorResponse();
}

Map<String, dynamic> _createServiceSpecJson(ServiceSpec service) {
  final payload = service.toJson();
  payload.remove('id');
  return payload;
}

Object? _jsonWithoutNulls(Object? value) {
  if (value == null) {
    return null;
  }

  if (value is Map) {
    final output = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) {
        continue;
      }
      final normalized = _jsonWithoutNulls(entry.value);
      if (normalized != null) {
        output[key] = normalized;
      }
    }
    return output;
  }

  if (value is Iterable) {
    return value.map(_jsonWithoutNulls).where((item) => item != null).toList();
  }

  return value;
}

Map<String, dynamic> _jsonMapWithoutNulls(Map<String, dynamic> value) {
  return (_jsonWithoutNulls(value) as Map).cast<String, dynamic>();
}

abstract final class ProjectRoles {
  static const member = 'member';
  static const admin = 'admin';
  static const developer = 'developer';
  static const roomCreator = 'room_creator';
  static const roomInventory = 'room_inventory';
  static const roomManager = 'room_manager';
  static const roomPoolManager = 'room_pool_manager';
  static const networkAdmin = 'network_admin';
  static const sessionInventory = 'session_inventory';
  static const agentCreator = 'agent_creator';
  static const agentInventory = 'agent_inventory';
  static const agentManager = 'agent_manager';
  static const repositoryCreator = 'repository_creator';
  static const repositoryInventory = 'repository_inventory';
  static const repositoryManager = 'repository_manager';
  static const feedCreator = 'feed_creator';
  static const feedInventory = 'feed_inventory';
  static const feedManager = 'feed_manager';
  static const oauthClientCreator = 'oauth_client_creator';
  static const oauthClientInventory = 'oauth_client_inventory';
  static const oauthClientManager = 'oauth_client_manager';
  static const apiKeyCreator = 'api_key_creator';
  static const apiKeyInventory = 'api_key_inventory';
  static const apiKeyManager = 'api_key_manager';
  static const serviceCreator = 'service_creator';
  static const serviceInventory = 'service_inventory';
  static const serviceManager = 'service_manager';
  static const serviceAccountCreator = 'service_account_creator';
  static const serviceAccountInventory = 'service_account_inventory';
  static const serviceAccountManager = 'service_account_manager';
  static const participantTokenCreator = 'participant_token_creator';
  static const mailboxCreator = 'mailbox_creator';
  static const mailboxInventory = 'mailbox_inventory';
  static const mailboxManager = 'mailbox_manager';
  static const routeCreator = 'route_creator';
  static const routeInventory = 'route_inventory';
  static const routeManager = 'route_manager';
  static const customDomainCreator = 'custom_domain_creator';
  static const customDomainInventory = 'custom_domain_inventory';
  static const customDomainManager = 'custom_domain_manager';
  static const scheduledTaskCreator = 'scheduled_task_creator';
  static const scheduledTaskInventory = 'scheduled_task_inventory';
  static const scheduledTaskManager = 'scheduled_task_manager';
  static const feedSubscriptionCreator = 'feed_subscription_creator';
  static const feedSubscriptionInventory = 'feed_subscription_inventory';
  static const feedSubscriptionManager = 'feed_subscription_manager';
  static const llmLoggerCreator = 'llm_logger_creator';
  static const llmLoggerInventory = 'llm_logger_inventory';
  static const llmLoggerManager = 'llm_logger_manager';
  static const llmProxyUser = 'llm_proxy_user';
  static const llmQuotaManager = 'llm_quota_manager';
  static const usageReporter = 'usage_reporter';
  static const billingManager = 'billing_manager';
  static const groupManager = 'group_manager';
  static const userProfileEditor = 'user_profile_editor';

  static const all = [
    member,
    admin,
    developer,
    roomCreator,
    roomInventory,
    roomManager,
    roomPoolManager,
    networkAdmin,
    sessionInventory,
    agentCreator,
    agentInventory,
    agentManager,
    repositoryCreator,
    repositoryInventory,
    repositoryManager,
    feedCreator,
    feedInventory,
    feedManager,
    oauthClientCreator,
    oauthClientInventory,
    oauthClientManager,
    apiKeyCreator,
    apiKeyInventory,
    apiKeyManager,
    serviceCreator,
    serviceInventory,
    serviceManager,
    serviceAccountCreator,
    serviceAccountInventory,
    serviceAccountManager,
    participantTokenCreator,
    mailboxCreator,
    mailboxInventory,
    mailboxManager,
    routeCreator,
    routeInventory,
    routeManager,
    customDomainCreator,
    customDomainInventory,
    customDomainManager,
    scheduledTaskCreator,
    scheduledTaskInventory,
    scheduledTaskManager,
    feedSubscriptionCreator,
    feedSubscriptionInventory,
    feedSubscriptionManager,
    llmLoggerCreator,
    llmLoggerInventory,
    llmLoggerManager,
    llmProxyUser,
    llmQuotaManager,
    usageReporter,
    billingManager,
    groupManager,
    userProfileEditor,
  ];
}

enum ProjectRole {
  none('none', 'None'),
  member(ProjectRoles.member, 'Member'),
  admin(ProjectRoles.admin, 'Admin'),
  developer(ProjectRoles.developer, 'Developer'),
  roomCreator(ProjectRoles.roomCreator, 'Room Creator'),
  roomInventory(ProjectRoles.roomInventory, 'Room Inventory'),
  roomManager(ProjectRoles.roomManager, 'Room Manager'),
  roomPoolManager(ProjectRoles.roomPoolManager, 'Room Pool Manager'),
  networkAdmin(ProjectRoles.networkAdmin, 'Network Admin'),
  sessionInventory(ProjectRoles.sessionInventory, 'Session Inventory'),
  agentCreator(ProjectRoles.agentCreator, 'Agent Creator'),
  agentInventory(ProjectRoles.agentInventory, 'Agent Inventory'),
  agentManager(ProjectRoles.agentManager, 'Agent Manager'),
  repositoryCreator(ProjectRoles.repositoryCreator, 'Repository Creator'),
  repositoryInventory(ProjectRoles.repositoryInventory, 'Repository Inventory'),
  repositoryManager(ProjectRoles.repositoryManager, 'Repository Manager'),
  feedCreator(ProjectRoles.feedCreator, 'Feed Creator'),
  feedInventory(ProjectRoles.feedInventory, 'Feed Inventory'),
  feedManager(ProjectRoles.feedManager, 'Feed Manager'),
  oauthClientCreator(ProjectRoles.oauthClientCreator, 'OAuth Client Creator'),
  oauthClientInventory(ProjectRoles.oauthClientInventory, 'OAuth Client Inventory'),
  oauthClientManager(ProjectRoles.oauthClientManager, 'OAuth Client Manager'),
  apiKeyCreator(ProjectRoles.apiKeyCreator, 'API Key Creator'),
  apiKeyInventory(ProjectRoles.apiKeyInventory, 'API Key Inventory'),
  apiKeyManager(ProjectRoles.apiKeyManager, 'API Key Manager'),
  serviceCreator(ProjectRoles.serviceCreator, 'Service Creator'),
  serviceInventory(ProjectRoles.serviceInventory, 'Service Inventory'),
  serviceManager(ProjectRoles.serviceManager, 'Service Manager'),
  serviceAccountCreator(ProjectRoles.serviceAccountCreator, 'Service Account Creator'),
  serviceAccountInventory(ProjectRoles.serviceAccountInventory, 'Service Account Inventory'),
  serviceAccountManager(ProjectRoles.serviceAccountManager, 'Service Account Manager'),
  participantTokenCreator(ProjectRoles.participantTokenCreator, 'Participant Token Creator'),
  mailboxCreator(ProjectRoles.mailboxCreator, 'Mailbox Creator'),
  mailboxInventory(ProjectRoles.mailboxInventory, 'Mailbox Inventory'),
  mailboxManager(ProjectRoles.mailboxManager, 'Mailbox Manager'),
  routeCreator(ProjectRoles.routeCreator, 'Route Creator'),
  routeInventory(ProjectRoles.routeInventory, 'Route Inventory'),
  routeManager(ProjectRoles.routeManager, 'Route Manager'),
  customDomainCreator(ProjectRoles.customDomainCreator, 'Custom Domain Creator'),
  customDomainInventory(ProjectRoles.customDomainInventory, 'Custom Domain Inventory'),
  customDomainManager(ProjectRoles.customDomainManager, 'Custom Domain Manager'),
  scheduledTaskCreator(ProjectRoles.scheduledTaskCreator, 'Scheduled Task Creator'),
  scheduledTaskInventory(ProjectRoles.scheduledTaskInventory, 'Scheduled Task Inventory'),
  scheduledTaskManager(ProjectRoles.scheduledTaskManager, 'Scheduled Task Manager'),
  feedSubscriptionCreator(ProjectRoles.feedSubscriptionCreator, 'Feed Subscription Creator'),
  feedSubscriptionInventory(ProjectRoles.feedSubscriptionInventory, 'Feed Subscription Inventory'),
  feedSubscriptionManager(ProjectRoles.feedSubscriptionManager, 'Feed Subscription Manager'),
  llmLoggerCreator(ProjectRoles.llmLoggerCreator, 'LLM Logger Creator'),
  llmLoggerInventory(ProjectRoles.llmLoggerInventory, 'LLM Logger Inventory'),
  llmLoggerManager(ProjectRoles.llmLoggerManager, 'LLM Logger Manager'),
  llmProxyUser(ProjectRoles.llmProxyUser, 'LLM Proxy User'),
  llmQuotaManager(ProjectRoles.llmQuotaManager, 'LLM Quota Manager'),
  usageReporter(ProjectRoles.usageReporter, 'Usage Reporter'),
  billingManager(ProjectRoles.billingManager, 'Billing Manager'),
  groupManager(ProjectRoles.groupManager, 'Group Manager'),
  userProfileEditor(ProjectRoles.userProfileEditor, 'User Profile Editor');

  const ProjectRole(this.relation, this.label);

  final String relation;
  final String label;

  static const assignable = [
    member,
    admin,
    developer,
    roomCreator,
    roomInventory,
    roomManager,
    roomPoolManager,
    networkAdmin,
    sessionInventory,
    agentCreator,
    agentInventory,
    agentManager,
    repositoryCreator,
    repositoryInventory,
    repositoryManager,
    feedCreator,
    feedInventory,
    feedManager,
    oauthClientCreator,
    oauthClientInventory,
    oauthClientManager,
    apiKeyCreator,
    apiKeyInventory,
    apiKeyManager,
    serviceCreator,
    serviceInventory,
    serviceManager,
    serviceAccountCreator,
    serviceAccountInventory,
    serviceAccountManager,
    participantTokenCreator,
    mailboxCreator,
    mailboxInventory,
    mailboxManager,
    routeCreator,
    routeInventory,
    routeManager,
    customDomainCreator,
    customDomainInventory,
    customDomainManager,
    scheduledTaskCreator,
    scheduledTaskInventory,
    scheduledTaskManager,
    feedSubscriptionCreator,
    feedSubscriptionInventory,
    feedSubscriptionManager,
    llmLoggerCreator,
    llmLoggerInventory,
    llmLoggerManager,
    llmProxyUser,
    llmQuotaManager,
    usageReporter,
    billingManager,
    groupManager,
    userProfileEditor,
  ];

  static ProjectRole fromRelation(String? relation) {
    for (final role in values) {
      if (role.relation == relation) {
        return role;
      }
    }
    return none;
  }
}

enum LlmQuotaSubjectType {
  user('users'),
  serviceAccount('service-accounts');

  const LlmQuotaSubjectType(this.path);

  final String path;
}

class LlmQuotaDefaults {
  const LlmQuotaDefaults({this.userMonthlyQuota, this.serviceAccountMonthlyQuota});

  factory LlmQuotaDefaults.fromJson(Map<String, dynamic> json) => LlmQuotaDefaults(
    userMonthlyQuota: (json['user_monthly_quota'] as num?)?.toDouble(),
    serviceAccountMonthlyQuota: (json['service_account_monthly_quota'] as num?)?.toDouble(),
  );

  final double? userMonthlyQuota;
  final double? serviceAccountMonthlyQuota;
}

class LlmQuotaState {
  const LlmQuotaState({
    required this.projectId,
    required this.subjectType,
    required this.subjectId,
    required this.monthlyQuota,
    required this.monthlyQuotaOverride,
    required this.balance,
    required this.spent,
    required this.resetsAt,
    required this.enabled,
  });

  factory LlmQuotaState.fromJson(Map<String, dynamic> json) => LlmQuotaState(
    projectId: json['project_id'] as String,
    subjectType: json['subject_type'] == 'service_account' ? LlmQuotaSubjectType.serviceAccount : LlmQuotaSubjectType.user,
    subjectId: json['subject_id'] as String,
    monthlyQuota: (json['monthly_quota'] as num?)?.toDouble(),
    monthlyQuotaOverride: (json['monthly_quota_override'] as num?)?.toDouble(),
    balance: (json['balance'] as num?)?.toDouble(),
    spent: (json['spent'] as num?)?.toDouble() ?? 0,
    resetsAt: DateTime.parse(json['resets_at'] as String),
    enabled: json['enabled'] as bool? ?? true,
  );

  final String projectId;
  final LlmQuotaSubjectType subjectType;
  final String subjectId;
  final double? monthlyQuota;
  final double? monthlyQuotaOverride;
  final double? balance;
  final double spent;
  final DateTime resetsAt;
  final bool enabled;
}

class AuthProvider {
  AuthProvider({required this.id, required this.svgLogo, required this.alt, required this.label});

  final String id;
  final String svgLogo;
  final String alt;
  final String label;

  factory AuthProvider.fromJson(Map<String, dynamic> json) => AuthProvider(
    id: json['id'] as String,
    svgLogo: json['svgLogo'] as String,
    alt: json['alt'] as String,
    label: json['label'] as String,
  );
}

class RoomConnectionInfo {
  RoomConnectionInfo({required this.jwt, required this.roomName, required this.projectId, required this.roomUrl});
  String jwt;
  String roomName;
  String projectId;
  Uri roomUrl;

  static RoomConnectionInfo fromJson(Map<String, dynamic> json) {
    return RoomConnectionInfo(
      jwt: json["jwt"],
      roomName: json["room_name"],
      projectId: json["project_id"],
      roomUrl: Uri.parse(json["room_url"]),
    );
  }
}

class AgentConnectionInfo {
  AgentConnectionInfo({required this.jwt, required this.agentName, required this.projectId, required this.agentUrl});
  String jwt;
  String agentName;
  String projectId;
  Uri agentUrl;

  static AgentConnectionInfo fromJson(Map<String, dynamic> json) {
    final agentName = json["agent_name"] as String;
    final projectId = json["project_id"] as String;
    final agentUrl = Uri.parse(json["agent_url"] as String);
    final legacySuffix = '/accounts/projects/${Uri.encodeComponent(projectId)}/agents/${Uri.encodeComponent(agentName)}/messages';
    final normalizedAgentUrl = agentUrl.path.endsWith(legacySuffix)
        ? agentUrl.replace(
            path:
                '${agentUrl.path.substring(0, agentUrl.path.length - legacySuffix.length)}/agents/${Uri.encodeComponent(projectId)}/${Uri.encodeComponent(agentName)}/messages',
          )
        : agentUrl;
    return AgentConnectionInfo(jwt: json["jwt"], agentName: agentName, projectId: projectId, agentUrl: normalizedAgentUrl);
  }
}

class RoomSession {
  final String id;
  final String? roomId;
  final String roomName;
  final DateTime createdAt;
  final bool isActive;
  final Map<String, num>? participants;
  final String kind;
  final String? agentId;
  final String? agentName;

  RoomSession({
    required this.id,
    required this.roomId,
    required this.roomName,
    required this.createdAt,
    required this.isActive,
    required this.participants,
    this.kind = 'room',
    this.agentId,
    this.agentName,
  });

  factory RoomSession.fromJson(Map<String, dynamic> json) => RoomSession(
    id: json["id"],
    roomId: json['room_id'] as String?,
    roomName: json['room_name'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    isActive: json['is_active'] as bool? ?? false,
    participants: json["participants"] == null ? null : {for (final k in (json["participants"] as Map).keys) k: json["participants"][k]},
    kind: json['kind'] as String? ?? 'room',
    agentId: json['agent_id'] as String?,
    agentName: json['agent_name'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'room_id': roomId,
    'room_name': roomName,
    'started_at': createdAt.toIso8601String(),
    'is_active': isActive,
    'kind': kind,
    if (agentId != null) 'agent_id': agentId,
    if (agentName != null) 'agent_name': agentName,
  };
}

class PersonalSession {
  const PersonalSession({
    required this.id,
    required this.clientType,
    required this.createdAt,
    required this.lastAuthenticatedAt,
    required this.lastSeenAt,
    required this.expiresAt,
    required this.oauthTokenCount,
    required this.iapSessionCount,
    required this.current,
    this.clientName,
    this.operatingSystem,
    this.deviceClass,
    this.friendlyName,
    this.city,
    this.region,
    this.countryCode,
    this.revokedAt,
  });

  final String id;
  final String clientType;
  final String? clientName;
  final String? operatingSystem;
  final String? deviceClass;
  final String? friendlyName;
  final String? city;
  final String? region;
  final String? countryCode;
  final DateTime createdAt;
  final DateTime lastAuthenticatedAt;
  final DateTime lastSeenAt;
  final DateTime expiresAt;
  final DateTime? revokedAt;
  final int oauthTokenCount;
  final int iapSessionCount;
  final bool current;

  factory PersonalSession.fromJson(Map<String, dynamic> json) => PersonalSession(
    id: json['id'] as String,
    clientType: json['client_type'] as String,
    clientName: json['client_name'] as String?,
    operatingSystem: json['operating_system'] as String?,
    deviceClass: json['device_class'] as String?,
    friendlyName: json['friendly_name'] as String?,
    city: json['city'] as String?,
    region: json['region'] as String?,
    countryCode: json['country_code'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    lastAuthenticatedAt: DateTime.parse(json['last_authenticated_at'] as String),
    lastSeenAt: DateTime.parse(json['last_seen_at'] as String),
    expiresAt: DateTime.parse(json['expires_at'] as String),
    revokedAt: json['revoked_at'] == null ? null : DateTime.parse(json['revoked_at'] as String),
    oauthTokenCount: json['oauth_token_count'] as int,
    iapSessionCount: json['iap_session_count'] as int,
    current: json['current'] as bool? ?? false,
  );
}

class RoomIapSession {
  const RoomIapSession({
    required this.id,
    required this.userId,
    required this.email,
    required this.clientType,
    required this.createdAt,
    required this.lastSeenAt,
    required this.expiresAt,
    this.firstName,
    this.lastName,
    this.clientName,
    this.operatingSystem,
    this.deviceClass,
    this.friendlyName,
    this.city,
    this.region,
    this.countryCode,
    this.revokedAt,
  });

  final String id;
  final String userId;
  final String? firstName;
  final String? lastName;
  final String email;
  final String clientType;
  final String? clientName;
  final String? operatingSystem;
  final String? deviceClass;
  final String? friendlyName;
  final String? city;
  final String? region;
  final String? countryCode;
  final DateTime createdAt;
  final DateTime lastSeenAt;
  final DateTime expiresAt;
  final DateTime? revokedAt;

  factory RoomIapSession.fromJson(Map<String, dynamic> json) => RoomIapSession(
    id: json['id'] as String,
    userId: json['user_id'] as String,
    firstName: json['first_name'] as String?,
    lastName: json['last_name'] as String?,
    email: json['email'] as String,
    clientType: json['client_type'] as String,
    clientName: json['client_name'] as String?,
    operatingSystem: json['operating_system'] as String?,
    deviceClass: json['device_class'] as String?,
    friendlyName: json['friendly_name'] as String?,
    city: json['city'] as String?,
    region: json['region'] as String?,
    countryCode: json['country_code'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    lastSeenAt: DateTime.parse(json['last_seen_at'] as String),
    expiresAt: DateTime.parse(json['expires_at'] as String),
    revokedAt: json['revoked_at'] == null ? null : DateTime.parse(json['revoked_at'] as String),
  );

  String get displayName {
    final fullName = '${firstName ?? ''} ${lastName ?? ''}'.trim();
    return fullName.isEmpty ? email : fullName;
  }
}

class Balance {
  Balance({
    required this.balance,
    required this.autoRechargeAmount,
    required this.autoRechargeThreshhold,
    required this.lastRecharge,
    required this.monthlyBudget,
    required this.autoRechargePaused,
    required this.autoRechargedThisMonth,
  });

  final double balance;
  final double? autoRechargeThreshhold;
  final double? autoRechargeAmount;
  final DateTime? lastRecharge;
  final double? monthlyBudget;
  final bool autoRechargePaused;
  final double? autoRechargedThisMonth;
}

class Transaction {
  Transaction({
    required this.id,
    required this.amount,
    required this.reference,
    required this.referenceType,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final double amount;
  final String? reference;
  final String? referenceType;
  final String description;
  final DateTime createdAt;
}

class Mailbox {
  final String? id;
  final String address;
  final String room;
  final String? roomId;
  final String queue;
  final bool public;
  final Map<String, String> annotations;

  Mailbox({
    this.id,
    required this.address,
    required this.room,
    this.roomId,
    required this.queue,
    required this.public,
    required this.annotations,
  });

  factory Mailbox.fromJson(Map<String, dynamic> json) => Mailbox(
    id: json['id'] as String?,
    address: json['address'] as String,
    room: json['room'] as String,
    roomId: json['room_id'] as String?,
    queue: json['queue'] as String,
    public: json['public'],
    annotations: (json['annotations'] as Map?)?.map((key, value) => MapEntry(key as String, value as String)) ?? {},
  );

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'address': address,
    'room': room,
    if (roomId != null) 'room_id': roomId,
    'queue': queue,
    'public': public,
    'annotations': annotations,
  };
}

class MailboxesPage {
  final List<Mailbox> mailboxes;
  final int total;
  final String? continuationToken;

  MailboxesPage({required this.mailboxes, required this.total, this.continuationToken});

  factory MailboxesPage.fromJson(Map<String, dynamic> json) {
    final list = json['mailboxes'] as List<dynamic>? ?? [];
    final mailboxes = list.whereType<Map<String, dynamic>>().map(Mailbox.fromJson).toList();
    return MailboxesPage(
      mailboxes: mailboxes,
      total: json.containsKey('total') ? _parseInt(json['total']) : mailboxes.length,
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class MailboxDelivery {
  MailboxDelivery({
    required this.id,
    required this.submissionId,
    required this.recipient,
    required this.messageId,
    required this.status,
    required this.submittedAt,
    required this.statusAt,
    required this.attemptCount,
    this.smtpCode,
    this.enhancedSmtpCode,
    this.reason,
    this.description,
    this.mxHost,
    this.tls,
    this.certificateVerified,
  });

  final String id;
  final String submissionId;
  final String recipient;
  final String messageId;
  final String status;
  final DateTime submittedAt;
  final DateTime statusAt;
  final int attemptCount;
  final int? smtpCode;
  final String? enhancedSmtpCode;
  final String? reason;
  final String? description;
  final String? mxHost;
  final bool? tls;
  final bool? certificateVerified;

  factory MailboxDelivery.fromJson(Map<String, dynamic> json) => MailboxDelivery(
    id: json['id'] as String,
    submissionId: json['submission_id'] as String,
    recipient: json['recipient'] as String,
    messageId: json['message_id'] as String,
    status: json['status'] as String,
    submittedAt: DateTime.parse(json['submitted_at'] as String),
    statusAt: DateTime.parse(json['status_at'] as String),
    attemptCount: _parseInt(json['attempt_count']),
    smtpCode: json['smtp_code'] == null ? null : _parseInt(json['smtp_code']),
    enhancedSmtpCode: json['enhanced_smtp_code'] as String?,
    reason: json['reason'] as String?,
    description: json['description'] as String?,
    mxHost: json['mx_host'] as String?,
    tls: json['tls'] as bool?,
    certificateVerified: json['certificate_verified'] as bool?,
  );
}

class MailboxDeliveriesPage {
  MailboxDeliveriesPage({required this.deliveries, required this.total});

  final List<MailboxDelivery> deliveries;
  final int total;

  factory MailboxDeliveriesPage.fromJson(Map<String, dynamic> json) {
    final deliveries = (json['deliveries'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MailboxDelivery.fromJson)
        .toList();
    return MailboxDeliveriesPage(deliveries: deliveries, total: json.containsKey('total') ? _parseInt(json['total']) : deliveries.length);
  }
}

class MailboxDeliveryEvent {
  MailboxDeliveryEvent({
    required this.id,
    required this.deliveryId,
    required this.provider,
    required this.providerEventId,
    required this.eventType,
    required this.status,
    required this.occurredAt,
    required this.receivedAt,
    this.attemptNo,
    this.smtpCode,
    this.enhancedSmtpCode,
    this.reason,
    this.description,
    this.mxHost,
    this.tls,
    this.certificateVerified,
  });

  final String id;
  final String deliveryId;
  final String provider;
  final String providerEventId;
  final String eventType;
  final String status;
  final DateTime occurredAt;
  final DateTime receivedAt;
  final int? attemptNo;
  final int? smtpCode;
  final String? enhancedSmtpCode;
  final String? reason;
  final String? description;
  final String? mxHost;
  final bool? tls;
  final bool? certificateVerified;

  factory MailboxDeliveryEvent.fromJson(Map<String, dynamic> json) => MailboxDeliveryEvent(
    id: json['id'] as String,
    deliveryId: json['delivery_id'] as String,
    provider: json['provider'] as String,
    providerEventId: json['provider_event_id'] as String,
    eventType: json['event_type'] as String,
    status: json['status'] as String,
    occurredAt: DateTime.parse(json['occurred_at'] as String),
    receivedAt: DateTime.parse(json['received_at'] as String),
    attemptNo: json['attempt_no'] == null ? null : _parseInt(json['attempt_no']),
    smtpCode: json['smtp_code'] == null ? null : _parseInt(json['smtp_code']),
    enhancedSmtpCode: json['enhanced_smtp_code'] as String?,
    reason: json['reason'] as String?,
    description: json['description'] as String?,
    mxHost: json['mx_host'] as String?,
    tls: json['tls'] as bool?,
    certificateVerified: json['certificate_verified'] as bool?,
  );
}

class MailboxDeliveryEventsPage {
  MailboxDeliveryEventsPage({required this.events, required this.total});

  final List<MailboxDeliveryEvent> events;
  final int total;

  factory MailboxDeliveryEventsPage.fromJson(Map<String, dynamic> json) {
    final events = (json['events'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MailboxDeliveryEvent.fromJson)
        .toList();
    return MailboxDeliveryEventsPage(events: events, total: json.containsKey('total') ? _parseInt(json['total']) : events.length);
  }
}

class Route {
  final String domain;
  final RouteSpec spec;

  Route({required this.domain, required this.spec});

  factory Route.fromJson(Map<String, dynamic> json) {
    final specJson = (json['spec'] as Map?)?.cast<String, dynamic>() ?? json;
    final spec = RouteSpec.fromJson(specJson);
    return Route(domain: json['domain'] as String? ?? spec.domain, spec: spec);
  }

  String get roomName => spec.backend.room?.name ?? '';
  String get agentName => spec.backend.agent?.name ?? '';
  String get port => spec.paths.isEmpty ? '' : spec.paths.first.targetPort?.toString() ?? '';
  Map<String, String> get annotations => spec.metadata.annotations;

  Map<String, dynamic> toJson() => {'domain': domain, 'spec': spec.toJson()};
}

class RouteMetadata {
  final String name;
  final Map<String, String> annotations;

  RouteMetadata({required this.name, this.annotations = const {}});

  factory RouteMetadata.fromJson(Map<String, dynamic> json) =>
      RouteMetadata(name: json['name'] as String, annotations: ((json['annotations'] as Map?) ?? {}).cast<String, String>());

  Map<String, dynamic> toJson() => {'name': name, 'annotations': annotations};
}

class RouteBackendTarget {
  final String name;
  final String? roomName;

  final String? artifactId;

  RouteBackendTarget({required this.name, this.roomName, this.artifactId});

  factory RouteBackendTarget.fromJson(Map<String, dynamic> json) =>
      RouteBackendTarget(name: json['name'] as String, roomName: json['room_name'] as String?, artifactId: json['artifact_id'] as String?);

  Map<String, dynamic> toJson() => {'name': name, 'room_name': ?roomName, 'artifact_id': ?artifactId};
}

class RouteBackend {
  final RouteBackendTarget? room;
  final RouteBackendTarget? agent;

  RouteBackend({this.room, this.agent});

  factory RouteBackend.fromJson(Map<String, dynamic> json) => RouteBackend(
    room: json['room'] is Map ? RouteBackendTarget.fromJson((json['room'] as Map).cast<String, dynamic>()) : null,
    agent: json['agent'] is Map ? RouteBackendTarget.fromJson((json['agent'] as Map).cast<String, dynamic>()) : null,
  );

  Map<String, dynamic> toJson() => {if (room != null) 'room': room!.toJson(), if (agent != null) 'agent': agent!.toJson()};
}

class RouteCorsRule {
  final List<String> allowedOrigins;
  final List<String> allowedMethods;
  final List<String> allowedHeaders;
  final List<String> exposeHeaders;
  final int maxAgeSeconds;
  final bool allowCredentials;

  RouteCorsRule({
    required this.allowedOrigins,
    this.allowedMethods = const ['GET', 'HEAD'],
    this.allowedHeaders = const [],
    this.exposeHeaders = const [],
    this.maxAgeSeconds = 3600,
    this.allowCredentials = false,
  });

  factory RouteCorsRule.fromJson(Map<String, dynamic> json) => RouteCorsRule(
    allowedOrigins: (json['allowedOrigins'] as List<dynamic>).cast<String>(),
    allowedMethods: ((json['allowedMethods'] as List<dynamic>?) ?? const ['GET', 'HEAD']).cast<String>(),
    allowedHeaders: ((json['allowedHeaders'] as List<dynamic>?) ?? const []).cast<String>(),
    exposeHeaders: ((json['exposeHeaders'] as List<dynamic>?) ?? const []).cast<String>(),
    maxAgeSeconds: json['maxAgeSeconds'] as int? ?? 3600,
    allowCredentials: json['allowCredentials'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'allowedOrigins': allowedOrigins,
    'allowedMethods': allowedMethods,
    'allowedHeaders': allowedHeaders,
    'exposeHeaders': exposeHeaders,
    'maxAgeSeconds': maxAgeSeconds,
    'allowCredentials': allowCredentials,
  };
}

class RouteContentSpec {
  final String subpath;
  final String? notFound;
  final List<RouteCorsRule> cors;
  final bool index;
  final bool iap;
  final String compression;

  RouteContentSpec({
    this.subpath = '',
    this.notFound,
    this.cors = const [],
    this.index = false,
    this.iap = false,
    this.compression = 'brotli',
  });

  factory RouteContentSpec.fromJson(Map<String, dynamic> json) => RouteContentSpec(
    subpath: json['subpath'] as String? ?? '',
    notFound: json['notFound'] as String?,
    cors: ((json['cors'] as List<dynamic>?) ?? const [])
        .whereType<Map>()
        .map((item) => RouteCorsRule.fromJson(item.cast<String, dynamic>()))
        .toList(),
    index: json['index'] as bool? ?? false,
    iap: json['iap'] as bool? ?? false,
    compression: json['compression'] as String? ?? 'brotli',
  );

  Map<String, dynamic> toJson() => {
    'subpath': subpath,
    if (notFound != null) 'notFound': notFound,
    'cors': cors.map((rule) => rule.toJson()).toList(),
    'index': index,
    'iap': iap,
    'compression': compression,
  };
}

class RoutePath {
  final String path;
  final String pathType;
  final bool stripPrefix;
  final Object? targetPort;
  final RouteContentSpec? targetContent;
  final String? unavailable;

  RoutePath({this.path = '/', this.pathType = 'prefix', this.stripPrefix = false, this.targetPort, this.targetContent, this.unavailable})
    : assert((targetPort == null) != (targetContent == null), 'RoutePath requires exactly one target'),
      assert(targetContent == null || !stripPrefix, 'content routes always strip the matched route path'),
      assert(targetContent == null || unavailable == null, 'unavailable is supported only for service paths');

  factory RoutePath.fromJson(Map<String, dynamic> json) => RoutePath(
    path: json['path'] as String? ?? '/',
    pathType: json['pathType'] as String? ?? 'prefix',
    stripPrefix: json['stripPrefix'] as bool? ?? false,
    targetPort: json['targetPort'],
    targetContent: json['targetContent'] is Map ? RouteContentSpec.fromJson((json['targetContent'] as Map).cast<String, dynamic>()) : null,
    unavailable: json['unavailable'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'path': path,
    'pathType': pathType,
    'stripPrefix': stripPrefix,
    if (targetPort != null) 'targetPort': targetPort,
    if (targetContent != null) 'targetContent': targetContent!.toJson(),
    if (unavailable != null) 'unavailable': unavailable,
  };
}

class RouteSpec {
  final String version;
  final String kind;
  final RouteMetadata metadata;
  final String domain;
  final RouteBackend backend;
  final List<RoutePath> paths;

  RouteSpec({
    this.version = 'v1',
    this.kind = 'Route',
    required this.metadata,
    required this.domain,
    required this.backend,
    List<RoutePath> paths = const [],
  }) : paths = List.unmodifiable(paths) {
    if (backend.agent != null) {
      for (final path in paths) {
        if (path.targetContent == null || path.targetPort != null || path.stripPrefix || path.unavailable != null) {
          throw ArgumentError('RouteSpec agent paths require targetContent without service options');
        }
      }
    }
  }

  factory RouteSpec.fromJson(Map<String, dynamic> json) {
    if (!json.containsKey('backend') && json.containsKey('room_name')) {
      return RouteSpec(
        metadata: RouteMetadata(name: json['domain'] as String, annotations: ((json['annotations'] as Map?) ?? {}).cast<String, String>()),
        domain: json['domain'] as String,
        backend: RouteBackend(room: RouteBackendTarget(name: json['room_name'] as String)),
        paths: [RoutePath(targetPort: json['port'] as Object)],
      );
    }
    final pathList = json['paths'] as List<dynamic>? ?? [];
    return RouteSpec(
      version: json['version'] as String? ?? 'v1',
      kind: json['kind'] as String? ?? 'Route',
      metadata: RouteMetadata.fromJson((json['metadata'] as Map).cast<String, dynamic>()),
      domain: json['domain'] as String,
      backend: RouteBackend.fromJson((json['backend'] as Map).cast<String, dynamic>()),
      paths: pathList.whereType<Map>().map((item) => RoutePath.fromJson(item.cast<String, dynamic>())).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'kind': kind,
    'metadata': metadata.toJson(),
    'domain': domain,
    'backend': backend.toJson(),
    'paths': paths.map((path) => path.toJson()).toList(),
  };
}

class RoutesPage {
  final List<Route> routes;
  final int total;
  final String? continuationToken;

  RoutesPage({required this.routes, required this.total, this.continuationToken});

  factory RoutesPage.fromJson(Map<String, dynamic> json) {
    final list = json['routes'] as List<dynamic>? ?? [];
    final routes = list.whereType<Map<String, dynamic>>().map(Route.fromJson).toList();
    return RoutesPage(
      routes: routes,
      total: json.containsKey('total') ? _parseInt(json['total']) : routes.length,
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class CustomDomainDnsRecord {
  const CustomDomainDnsRecord({required this.name, required this.type, required this.data});

  final String name;
  final String type;
  final String data;

  factory CustomDomainDnsRecord.fromJson(Map<String, dynamic> json) =>
      CustomDomainDnsRecord(name: json['name'] as String, type: json['type'] as String, data: json['data'] as String);

  Map<String, dynamic> toJson() => {'name': name, 'type': type, 'data': data};
}

class CustomDomainCondition {
  const CustomDomainCondition({
    required this.type,
    required this.status,
    required this.reason,
    required this.message,
    required this.observedAt,
  });

  final String type;
  final String status;
  final String reason;
  final String message;
  final DateTime observedAt;

  factory CustomDomainCondition.fromJson(Map<String, dynamic> json) => CustomDomainCondition(
    type: json['type'] as String,
    status: json['status'] as String,
    reason: json['reason'] as String,
    message: json['message'] as String? ?? '',
    observedAt: DateTime.parse(json['observed_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'type': type,
    'status': status,
    'reason': reason,
    'message': message,
    'observed_at': observedAt.toUtc().toIso8601String(),
  };
}

class CustomDomain {
  const CustomDomain({
    required this.domain,
    required this.projectId,
    required this.phase,
    required this.available,
    required this.routingRecords,
    required this.conditions,
    required this.createdAt,
    this.dnsAuthorizationRecord,
    this.certificateState,
    this.mapEntryState,
  });

  final String domain;
  final String projectId;
  final String phase;
  final bool available;
  final CustomDomainDnsRecord? dnsAuthorizationRecord;
  final List<CustomDomainDnsRecord> routingRecords;
  final String? certificateState;
  final String? mapEntryState;
  final List<CustomDomainCondition> conditions;
  final DateTime createdAt;

  bool get wildcard => domain.startsWith('*.');

  factory CustomDomain.fromJson(Map<String, dynamic> json) => CustomDomain(
    domain: json['domain'] as String,
    projectId: json['project_id'] as String,
    phase: json['phase'] as String,
    available: json['available'] as bool? ?? false,
    dnsAuthorizationRecord: json['dns_authorization_record'] is Map
        ? CustomDomainDnsRecord.fromJson((json['dns_authorization_record'] as Map).cast<String, dynamic>())
        : null,
    routingRecords: ((json['routing_records'] as List<dynamic>?) ?? const [])
        .whereType<Map>()
        .map((record) => CustomDomainDnsRecord.fromJson(record.cast<String, dynamic>()))
        .toList(),
    certificateState: json['certificate_state'] as String?,
    mapEntryState: json['map_entry_state'] as String?,
    conditions: ((json['conditions'] as List<dynamic>?) ?? const [])
        .whereType<Map>()
        .map((condition) => CustomDomainCondition.fromJson(condition.cast<String, dynamic>()))
        .toList(),
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'domain': domain,
    'project_id': projectId,
    'phase': phase,
    'available': available,
    'dns_authorization_record': dnsAuthorizationRecord?.toJson(),
    'routing_records': routingRecords.map((record) => record.toJson()).toList(),
    'certificate_state': certificateState,
    'map_entry_state': mapEntryState,
    'conditions': conditions.map((condition) => condition.toJson()).toList(),
    'created_at': createdAt.toUtc().toIso8601String(),
  };
}

class CustomDomainsPage {
  const CustomDomainsPage({required this.customDomains, this.continuationToken});

  final List<CustomDomain> customDomains;
  final String? continuationToken;

  factory CustomDomainsPage.fromJson(Map<String, dynamic> json) => CustomDomainsPage(
    customDomains: ((json['custom_domains'] as List<dynamic>?) ?? const [])
        .whereType<Map>()
        .map((domain) => CustomDomain.fromJson(domain.cast<String, dynamic>()))
        .toList(),
    continuationToken: json['continuation_token'] as String?,
  );
}

class Feed {
  final String id;
  final String projectId;
  final DateTime createdAt;
  final String name;
  final String description;
  final String visibility;
  final bool paused;
  final Map<String, String> annotations;
  final Object? messageSchema;
  final String status;

  Feed({
    required this.id,
    required this.projectId,
    required this.createdAt,
    required this.name,
    required this.description,
    required this.visibility,
    required this.paused,
    required this.annotations,
    required this.messageSchema,
    this.status = 'ready',
  });

  factory Feed.fromJson(Map<String, dynamic> json) => Feed(
    id: json['id'] as String,
    projectId: json['project_id'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    name: json['name'] as String,
    description: json['description'] as String? ?? '',
    visibility: json['visibility'] as String? ?? 'private',
    paused: json['paused'] as bool? ?? false,
    annotations: ((json['annotations'] as Map?) ?? {}).cast<String, String>(),
    messageSchema: json['message_schema'],
    status: json['status'] as String? ?? 'ready',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'project_id': projectId,
    'created_at': createdAt.toIso8601String(),
    'name': name,
    'description': description,
    'visibility': visibility,
    'paused': paused,
    'annotations': annotations,
    'message_schema': messageSchema,
    'status': status,
  };
}

class FeedsPage {
  final List<Feed> feeds;
  final int total;
  final String? continuationToken;

  FeedsPage({required this.feeds, required this.total, this.continuationToken});

  factory FeedsPage.fromJson(Map<String, dynamic> json) {
    final list = json['feeds'] as List<dynamic>? ?? [];
    final feeds = list.whereType<Map<String, dynamic>>().map(Feed.fromJson).toList();
    return FeedsPage(
      feeds: feeds,
      total: json.containsKey('total') ? _parseInt(json['total']) : feeds.length,
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class FeedSubscription {
  final String id;
  final String feedId;
  final String projectId;
  final String room;
  final String? roomId;
  final String path;
  final String? filenameDatetimeFormat;
  final DateTime createdAt;
  final Map<String, String> annotations;
  final String status;

  FeedSubscription({
    required this.id,
    required this.feedId,
    required this.projectId,
    required this.room,
    required this.roomId,
    required this.path,
    required this.filenameDatetimeFormat,
    required this.createdAt,
    required this.annotations,
    this.status = 'ready',
  });

  factory FeedSubscription.fromJson(Map<String, dynamic> json) => FeedSubscription(
    id: json['id'] as String,
    feedId: json['feed_id'] as String,
    projectId: json['project_id'] as String,
    room: json['room'] as String,
    roomId: json['room_id'] as String?,
    path: json['path'] as String,
    filenameDatetimeFormat: json['filename_datetime_format'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    annotations: ((json['annotations'] as Map?) ?? {}).cast<String, String>(),
    status: json['status'] as String? ?? 'ready',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'feed_id': feedId,
    'project_id': projectId,
    'room': room,
    if (roomId != null) 'room_id': roomId,
    'path': path,
    if (filenameDatetimeFormat != null) 'filename_datetime_format': filenameDatetimeFormat,
    'created_at': createdAt.toIso8601String(),
    'annotations': annotations,
    'status': status,
  };
}

class LlmLogger {
  final String id;
  final String projectId;
  final String destinationFeedId;
  final String filterExpression;
  final bool paused;
  final DateTime createdAt;
  final Map<String, String> annotations;

  LlmLogger({
    required this.id,
    required this.projectId,
    required this.destinationFeedId,
    required this.filterExpression,
    required this.paused,
    required this.createdAt,
    required this.annotations,
  });

  factory LlmLogger.fromJson(Map<String, dynamic> json) => LlmLogger(
    id: json['id'] as String,
    projectId: json['project_id'] as String,
    destinationFeedId: json['destination_feed_id'] as String,
    filterExpression: json['filter_expression'] as String,
    paused: json['paused'] as bool? ?? false,
    createdAt: DateTime.parse(json['created_at'] as String),
    annotations: ((json['annotations'] as Map?) ?? {}).cast<String, String>(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'project_id': projectId,
    'destination_feed_id': destinationFeedId,
    'filter_expression': filterExpression,
    'paused': paused,
    'created_at': createdAt.toIso8601String(),
    'annotations': annotations,
  };
}

class ProjectRepository {
  final String id;
  final String projectId;
  final String name;
  final String description;
  final Map<String, String> annotations;
  final DateTime createdAt;

  ProjectRepository({
    required this.id,
    required this.projectId,
    required this.name,
    required this.description,
    required this.annotations,
    required this.createdAt,
  });

  factory ProjectRepository.fromJson(Map<String, dynamic> json) => ProjectRepository(
    id: json['id'] as String,
    projectId: json['project_id'] as String,
    name: json['name'] as String,
    description: json['description'] as String? ?? '',
    annotations: ((json['annotations'] as Map?) ?? {}).cast<String, String>(),
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'project_id': projectId,
    'name': name,
    'description': description,
    'annotations': annotations,
    'created_at': createdAt.toIso8601String(),
  };
}

class ProjectRepositoryTag {
  final String tag;
  final String? digest;
  final String? mediaType;
  final int? manifestSize;

  ProjectRepositoryTag({required this.tag, this.digest, this.mediaType, this.manifestSize});

  factory ProjectRepositoryTag.fromJson(Map<String, dynamic> json) => ProjectRepositoryTag(
    tag: json['tag'] as String,
    digest: json['digest'] as String?,
    mediaType: json['media_type'] as String?,
    manifestSize: json['manifest_size'] as int?,
  );

  Map<String, dynamic> toJson() => {
    'tag': tag,
    if (digest != null) 'digest': digest,
    if (mediaType != null) 'media_type': mediaType,
    if (manifestSize != null) 'manifest_size': manifestSize,
  };
}

class ProjectRepositoryImage {
  final String digest;
  final List<String> tags;
  final String? mediaType;
  final int? manifestSize;
  final int? imageSize;
  final DateTime? updatedAt;

  ProjectRepositoryImage({required this.digest, required this.tags, this.mediaType, this.manifestSize, this.imageSize, this.updatedAt});

  factory ProjectRepositoryImage.fromJson(Map<String, dynamic> json) => ProjectRepositoryImage(
    digest: json['digest'] as String,
    tags: (json['tags'] as List<dynamic>? ?? const []).whereType<String>().toList(),
    mediaType: json['media_type'] as String?,
    manifestSize: json['manifest_size'] as int?,
    imageSize: json['image_size'] as int?,
    updatedAt: json['updated_at'] is String ? DateTime.tryParse(json['updated_at'] as String) : null,
  );

  Map<String, dynamic> toJson() => {
    'digest': digest,
    'tags': tags,
    if (mediaType != null) 'media_type': mediaType,
    if (manifestSize != null) 'manifest_size': manifestSize,
    if (imageSize != null) 'image_size': imageSize,
    if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
  };
}

class ProjectRepositoryImagesPage {
  final List<ProjectRepositoryImage> images;
  final int total;
  final String? continuationToken;

  ProjectRepositoryImagesPage({required this.images, required this.total, this.continuationToken});

  factory ProjectRepositoryImagesPage.fromJson(Map<String, dynamic> json) {
    final list = json['images'] as List<dynamic>? ?? [];
    final images = list.whereType<Map>().map((item) => ProjectRepositoryImage.fromJson(item.cast<String, dynamic>())).toList();
    return ProjectRepositoryImagesPage(
      images: images,
      total: json.containsKey('total') ? _parseInt(json['total']) : images.length,
      continuationToken: json['next_last'] as String?,
    );
  }
}

class MeshagentRepositoriesPage {
  final List<ProjectRepository> repositories;
  final int total;
  final String? continuationToken;

  MeshagentRepositoriesPage({required this.repositories, required this.total, this.continuationToken});

  factory MeshagentRepositoriesPage.fromJson(Map<String, dynamic> json) {
    final list = json['repositories'] as List<dynamic>? ?? [];
    final repositories = list.whereType<Map>().map((m) => ProjectRepository.fromJson(m.cast<String, dynamic>())).toList();
    return MeshagentRepositoriesPage(
      repositories: repositories,
      total: json.containsKey('total') ? _parseInt(json['total']) : repositories.length,
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class MeshagentServicesPage {
  final List<ServiceSpec> services;
  final int total;

  MeshagentServicesPage({required this.services, required this.total});

  factory MeshagentServicesPage.fromJson(Map<String, dynamic> json) {
    final list = json['services'] as List<dynamic>? ?? [];
    return MeshagentServicesPage(
      services: list.whereType<Map>().map((m) => ServiceSpec.fromJson(m.cast<String, dynamic>())).toList(),
      total: _parseInt(json['total']),
    );
  }
}

class MeshagentApiKeysPage {
  final List<Map<String, dynamic>> keys;
  final int total;

  MeshagentApiKeysPage({required this.keys, required this.total});

  factory MeshagentApiKeysPage.fromJson(Map<String, dynamic> json) {
    final list = json['keys'] as List<dynamic>? ?? [];
    return MeshagentApiKeysPage(
      keys: list.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList(),
      total: json.containsKey('total') ? _parseInt(json['total']) : list.length,
    );
  }
}

// ---------------------------
// Scheduled Tasks models
// ---------------------------

class ScheduledTask {
  ScheduledTask({
    required this.id,
    required this.projectId,
    required this.roomId,
    required this.roomName,
    required this.spec,
    this.queueName,
    Map<String, dynamic>? payload,
    this.container,
    required this.schedule,
    required this.active,
    required this.once,
    required this.annotations,
    this.storageWritePath,
    this.lastRunId,
    this.lastStartTime,
    this.lastEndTime,
    this.lastStatus,
    this.lastReturnMessage,
  }) : payload = payload ?? const <String, dynamic>{};

  final String id;
  final String projectId;
  final String roomId;
  final String roomName;
  final ScheduledTaskSpec spec;
  final String? queueName;
  final ContainerSpec? container;

  /// Server-side payload is commonly a JSON-string or opaque string.
  /// Keep it as dynamic if you want to allow either Map or String.
  final Map<String, dynamic> payload;

  final String schedule;
  final bool active;
  final bool once;
  final String? storageWritePath;

  final int? lastRunId;
  final DateTime? lastStartTime;
  final DateTime? lastEndTime;
  final String? lastStatus;
  final String? lastReturnMessage;
  final Map<String, String> annotations;

  factory ScheduledTask.fromJson(Map<String, dynamic> json) => ScheduledTask(
    id: json['id'] as String,
    projectId: json['project_id'] as String,
    roomId: json['room_id'] as String,
    roomName: json['room_name'] as String,
    spec: ScheduledTaskSpec.fromJson((json['spec'] as Map).cast<String, dynamic>()),
    queueName: json['queue_name'] as String?,
    payload: (json['payload'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{},
    container: json['container'] == null ? null : ContainerSpec.fromJson((json['container'] as Map).cast<String, dynamic>()),
    schedule: json['schedule'] as String,
    active: (json['active'] as bool?) ?? true,
    once: (json['once'] as bool?) ?? false,
    annotations: (json['annotations'] as Map).cast<String, String>(),
    storageWritePath: json['storage_write_path'] as String?,
    lastRunId: (json['last_run_id'] as num?)?.toInt(),
    lastStartTime: json['last_start_time'] == null ? null : DateTime.parse(json['last_start_time'] as String),
    lastEndTime: json['last_end_time'] == null ? null : DateTime.parse(json['last_end_time'] as String),
    lastStatus: json['last_status'] as String?,
    lastReturnMessage: json['last_return_message'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'project_id': projectId,
    'room_name': roomName,
    'spec': spec.toJson(),
    'room_id': roomId,
    if (queueName != null) 'queue_name': queueName,
    'payload': payload,
    if (container != null) 'container': container!.toJson(),
    'schedule': schedule,
    'active': active,
    'once': once,
    'annotations': annotations,
    if (storageWritePath != null) 'storage_write_path': storageWritePath,
    if (lastRunId != null) 'last_run_id': lastRunId,
    if (lastStartTime != null) 'last_start_time': lastStartTime!.toIso8601String(),
    if (lastEndTime != null) 'last_end_time': lastEndTime!.toIso8601String(),
    if (lastStatus != null) 'last_status': lastStatus,
    if (lastReturnMessage != null) 'last_return_message': lastReturnMessage,
  };
}

class ScheduledTasksPage {
  final List<ScheduledTask> tasks;
  final int total;
  final bool hasTotal;
  final String? continuationToken;

  ScheduledTasksPage({required this.tasks, required this.total, this.hasTotal = true, this.continuationToken});

  factory ScheduledTasksPage.fromJson(Map<String, dynamic> json) {
    final list = json['tasks'] as List<dynamic>? ?? [];
    final tasks = list.whereType<Map>().map((m) => ScheduledTask.fromJson(m.cast<String, dynamic>())).toList();
    final hasTotal = json.containsKey('total');
    return ScheduledTasksPage(
      tasks: tasks,
      total: hasTotal ? _parseInt(json['total']) : tasks.length,
      hasTotal: hasTotal,
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class _CreateScheduledTaskRequest {
  _CreateScheduledTaskRequest({required this.spec});

  final ScheduledTaskSpec spec;

  Map<String, dynamic> toJson() => {'spec': spec.toJson()};
}

class _UpdateScheduledTaskRequest {
  _UpdateScheduledTaskRequest({required this.spec});

  final ScheduledTaskSpec spec;

  Map<String, dynamic> toJson() => {'spec': spec.toJson()};
}

class ScheduledScriptStackFrame {
  const ScheduledScriptStackFrame({required this.line, required this.column});

  final int line;
  final int column;

  factory ScheduledScriptStackFrame.fromJson(Map<String, dynamic> json) =>
      ScheduledScriptStackFrame(line: json['line'] as int, column: json['column'] as int);
}

class ScheduledScriptDiagnostic {
  const ScheduledScriptDiagnostic({required this.kind, required this.stack});

  final String kind;
  final List<ScheduledScriptStackFrame> stack;

  factory ScheduledScriptDiagnostic.fromJson(Map<String, dynamic> json) => ScheduledScriptDiagnostic(
    kind: json['kind'] as String,
    stack: (json['stack'] as List).cast<Map<String, dynamic>>().map(ScheduledScriptStackFrame.fromJson).toList(),
  );
}

class ScheduledTaskRun {
  ScheduledTaskRun({
    required this.id,
    required this.taskId,
    required this.projectId,
    required this.roomId,
    required this.roomName,
    this.queuedMessageId,
    required this.target,
    required this.status,
    this.error,
    this.errorCode,
    this.diagnostic,
    this.containerId,
    required this.scheduledTime,
    this.timeoutAt,
    this.startedAt,
    this.leaseExpiresAt,
    this.attemptCount = 0,
    this.completedAt,
  });

  final String id;
  final String taskId;
  final String projectId;
  final String roomId;
  final String roomName;
  final String? queuedMessageId;
  final String target;
  final String status;
  final int attemptCount;
  final String? error;
  final String? errorCode;
  final ScheduledScriptDiagnostic? diagnostic;
  final String? containerId;
  final DateTime scheduledTime;
  final DateTime? timeoutAt;
  final DateTime? startedAt;
  final DateTime? leaseExpiresAt;
  final DateTime? completedAt;

  factory ScheduledTaskRun.fromJson(Map<String, dynamic> json) => ScheduledTaskRun(
    id: json['id'] as String,
    taskId: json['task_id'] as String,
    projectId: json['project_id'] as String,
    roomId: json['room_id'] as String,
    roomName: json['room_name'] as String,
    queuedMessageId: json['queued_message_id'] as String?,
    target: json['target'] as String,
    status: json['status'] as String,
    attemptCount: _parseInt(json['attempt_count']),
    error: json['error'] as String?,
    errorCode: json['error_code'] as String?,
    diagnostic: json['diagnostic'] == null ? null : ScheduledScriptDiagnostic.fromJson(json['diagnostic'] as Map<String, dynamic>),
    containerId: json['container_id'] as String?,
    scheduledTime: DateTime.parse(json['scheduled_time'] as String),
    timeoutAt: json['timeout_at'] == null ? null : DateTime.parse(json['timeout_at'] as String),
    startedAt: json['started_at'] == null ? null : DateTime.parse(json['started_at'] as String),
    leaseExpiresAt: json['lease_expires_at'] == null ? null : DateTime.parse(json['lease_expires_at'] as String),
    completedAt: json['completed_at'] == null ? null : DateTime.parse(json['completed_at'] as String),
  );
}

class ScheduledTaskRunsPage {
  final List<ScheduledTaskRun> runs;
  final int total;

  ScheduledTaskRunsPage({required this.runs, required this.total});

  factory ScheduledTaskRunsPage.fromJson(Map<String, dynamic> json) {
    final list = json['runs'] as List<dynamic>? ?? [];
    return ScheduledTaskRunsPage(
      runs: list.whereType<Map>().map((m) => ScheduledTaskRun.fromJson(m.cast<String, dynamic>())).toList(),
      total: _parseInt(json['total']),
    );
  }
}

enum ServiceTelemetrySignal { logs, traces, metrics }

class RoomToolkitToolDescription {
  const RoomToolkitToolDescription({required this.name, required this.description, required this.inputSchema});

  final String name;
  final String description;
  final Map<String, dynamic> inputSchema;

  factory RoomToolkitToolDescription.fromJson(Map<String, dynamic> json) => RoomToolkitToolDescription(
    name: json['name'] as String,
    description: json['description'] as String,
    inputSchema: json['input_schema'] as Map<String, dynamic>,
  );
}

class RoomToolkitDescription {
  const RoomToolkitDescription({required this.name, required this.description, required this.tools});

  final String name;
  final String description;
  final List<RoomToolkitToolDescription> tools;

  factory RoomToolkitDescription.fromJson(Map<String, dynamic> json) => RoomToolkitDescription(
    name: json['name'] as String,
    description: json['description'] as String,
    tools: (json['tools'] as List).map((tool) => RoomToolkitToolDescription.fromJson(tool)).toList(),
  );
}

enum MeshagentConsistency { fast, high }

enum ProjectCreationStage {
  created('created'),
  queued('queued'),
  provisioning('provisioning'),
  verifyingAccess('verifying_access'),
  ready('ready'),
  pending('pending');

  const ProjectCreationStage(this.wireName);

  final String wireName;

  static ProjectCreationStage? _parse(Object? value) {
    for (final stage in values) {
      if (stage.wireName == value) return stage;
    }
    return null;
  }
}

class ProjectCreationEvent {
  const ProjectCreationEvent(this.stage, {this.project});

  final ProjectCreationStage stage;

  /// The project record from the [ProjectCreationStage.created] event.
  final Map<String, dynamic>? project;
}

class SignupOfferRedemption {
  const SignupOfferRedemption({this.creditCents, this.callToActionUrl});

  /// Older servers return no details after a successful redemption.
  final int? creditCents;

  /// An optional destination for onboarding only. Redeeming never navigates by itself.
  final Uri? callToActionUrl;

  static Uri? parseCallToActionUrl(String value) {
    final url = value.trim();
    if (url.isEmpty || url.length > 2048 || RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(url)) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !const {'https', 'http'}.contains(uri.scheme) || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    if (uri.port < 1 || uri.port > 65535 || RegExp(r'^https?://[^/?#]*@', caseSensitive: false).hasMatch(url)) return null;
    return uri;
  }
}

/// A client to interact with the accounts routes.
class Meshagent {
  /// Creates an instance of [Meshagent].
  ///
  /// [baseUrl] is the root URL of your server, e.g. 'http://localhost:8080'.
  /// [token] is your Bearer token for authorization.
  Meshagent({required this.baseUrl, this.token = '', AccessTokenProvider? tokenProvider, http.Client? client})
    : _httpClient = _TokenProviderClient(client ?? http.Client(), tokenProvider ?? SimpleAccessTokenProvider(token));

  Meshagent._(this.baseUrl, this.token, this._httpClient);

  /// Uses the same transport and credentials with a different read consistency.
  /// The original client owns the transport.
  Meshagent withConsistency(MeshagentConsistency consistency) => Meshagent._(
    baseUrl,
    token,
    _TokenProviderClient(_httpClient._inner, _httpClient.tokenProvider, consistency: consistency, ownsInner: false),
  );

  factory Meshagent.withTokenProvider({
    required String baseUrl,
    required String token,
    required AccessTokenProvider tokenProvider,
    http.Client? client,
  }) {
    return Meshagent(baseUrl: baseUrl, token: token, tokenProvider: tokenProvider, client: client);
  }

  final String baseUrl;
  final String token;
  final _TokenProviderClient _httpClient;
  http.Client get httpClient => _httpClient;

  late final FilesClient _files = FilesClient(this);
  late final MailboxesClient mailboxes = MailboxesClient(this);
  RoomRestClient room({String? name, String? projectId, String? participantToken, AccessTokenProvider? participantTokenProvider}) =>
      RoomRestClient._(this, name, projectId, participantToken, participantTokenProvider);

  ManagedAgentRestClient agent({String? name, String? projectId, String? roomName}) =>
      ManagedAgentRestClient._(this, name, projectId, roomName);

  MailboxClient mailbox({required String address, required String projectId}) =>
      MailboxClient(this, projectId: projectId, address: address);

  TargetFilesClient _siteFiles(FilesTargetKind kind) => FilesClient(this, send: _httpClient.sendWithoutToken).forSite(kind);

  void close() => httpClient.close();

  Future<List<Map<String, dynamic>>> listServiceTelemetry({
    required String projectId,
    required String serviceId,
    required ServiceTelemetrySignal signal,
    String? roomName,
  }) async {
    final path = [
      'accounts',
      'projects',
      projectId,
      if (roomName != null) ...['rooms', roomName],
      'services',
      serviceId,
      'telemetry',
      signal.name,
    ].map(Uri.encodeComponent).join('/');
    final response = await httpClient.get(Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$path'));
    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to load service ${signal.name}.', response);
    }
    return (jsonDecode(response.body)[signal.name] as List).cast<Map<String, dynamic>>();
  }

  Future<ToolCallOutput> _invokeToolkit(
    Uri uri,
    String? participantToken,
    ToolInput input, {
    bool? websocket,
    bool nativeHttp = false,
  }) async {
    if (!nativeHttp && (websocket ?? input is ToolStreamInput)) {
      return readToolkitResult(toolkitWebSocket(uri, participantToken, input));
    }
    if (input is! ToolContentInput) throw ArgumentError('Streamed input requires WebSocket');
    final request = http.Request('POST', uri)
      ..followRedirects = false
      ..headers['Content-Type'] = toolkitContentType
      ..headers['Accept'] = nativeHttp ? '*/*' : 'text/event-stream';
    final content = input.content;
    if (!nativeHttp) {
      request.bodyBytes = content.pack();
    } else {
      switch (content) {
        case JsonContent(:final json):
          request.headers['Content-Type'] = 'application/json';
          request.bodyBytes = utf8.encode(jsonEncode(json));
        case TextContent(:final text):
          request.headers['Content-Type'] = 'text/plain; charset=utf-8';
          request.bodyBytes = utf8.encode(text);
        case FileContent(:final mimeType, :final name, :final data):
          request.headers['Content-Type'] = mimeType;
          final filename = Uri.encodeComponent(
            name,
          ).replaceAllMapped(RegExp(r"['()*]"), (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16)}');
          request.headers['Content-Disposition'] = "attachment; filename*=UTF-8''$filename";
          request.bodyBytes = data;
        case BinaryContent(:final data, :final headers) when headers.isEmpty:
          request.headers['Content-Type'] = 'application/octet-stream';
          request.bodyBytes = data;
        default:
          request.bodyBytes = content.pack();
      }
    }
    final response = await _sendToolkit(request, participantToken);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MeshagentException.fromResponse('Room toolkit request failed.', await http.Response.fromStream(response));
    }
    if (nativeHttp) return ToolContentOutput(await toolkitHttpResult(response));
    if (!(response.headers['content-type'] ?? '').startsWith('text/event-stream')) {
      await response.stream.listen(null).cancel();
      throw MeshagentException('Expected a toolkit SSE response');
    }
    return readToolkitResult(toolkitSse(response.stream));
  }

  Future<http.StreamedResponse> _sendToolkit(http.BaseRequest request, String? token) =>
      token == null ? _httpClient.sendWithoutToken(request) : _httpClient.sendWithToken(request, token);

  Future<List<RoomToolkitDescription>> _listToolkits(Uri uri, String? participantToken) async {
    final request = http.Request('GET', uri)..followRedirects = false;
    final response = await http.Response.fromStream(await _sendToolkit(request, participantToken));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MeshagentException.fromResponse('Room toolkit request failed.', response);
    }
    final result = jsonDecode(response.body) as Map<String, dynamic>;
    return (result['toolkits'] as List).map((entry) => RoomToolkitDescription.fromJson(entry)).toList();
  }

  Future<MeshagentDeploymentConfig> getConfig() async {
    final request = http.Request('GET', Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/config'))..followRedirects = false;
    final streamed = await httpClient.send(request);
    final data = BytesBuilder(copy: false);
    await for (final chunk in streamed.stream) {
      if (data.length + chunk.length > 1024 * 1024) throw MeshagentException('Deployment config response exceeds its size limit');
      data.add(chunk);
    }
    final response = http.Response.bytes(data.takeBytes(), streamed.statusCode, headers: streamed.headers);
    if (response.statusCode != 200) throw MeshagentException.fromResponse('Unable to read deployment config.', response);
    return MeshagentDeploymentConfig.fromJson((jsonDecode(response.body) as Map).cast<String, dynamic>());
  }

  Map<String, dynamic> _secretPayload({
    String? projectId,
    String? name,
    String? type,
    bool? httpOnly,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? annotations,
  }) {
    return <String, dynamic>{
      'project_id': ?projectId,
      'name': ?name,
      'type': ?type,
      'http_only': ?httpOnly,
      'metadata': ?metadata,
      'annotations': ?annotations,
    };
  }

  Map<String, dynamic> _secretSearchPayload({
    String? filter,
    String? name,
    String? type,
    bool? httpOnly,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? annotations,
    int pageSize = 100,
    String? continuationToken,
  }) {
    return <String, dynamic>{
      'page_size': pageSize,
      'filter': ?filter,
      'name': ?name,
      'type': ?type,
      'http_only': ?httpOnly,
      'metadata': ?metadata,
      'annotations': ?annotations,
      'continuation_token': ?continuationToken,
    };
  }

  Map<String, dynamic> _secretVersionPayload({required Uint8List value, bool setCurrent = true}) {
    return <String, dynamic>{'value_base64': base64Encode(value), 'set_current': setCurrent};
  }

  /// POST /accounts/projects/{project_id}/mailboxes
  /// Body: { "address", "room", "queue" }
  /// Returns {} on success.
  Future<void> createMailbox({
    required String projectId,
    required String address,
    String? room,
    String? queue,
    bool public = false,
    Map<String, String> annotations = const {},
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/mailboxes');
    final body = {'address': address, 'room': room, 'queue': queue, 'public': public, 'annotations': annotations};

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode == 409) {
      throw MeshagentException(
        'Failed to create mailbox. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create mailbox. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// PUT /accounts/projects/{project_id}/mailboxes/{address}
  /// Body: { "room", "queue" }
  /// Returns {} on success.
  Future<void> updateMailbox({
    required String projectId,
    required String address,
    String? room,
    String? queue,
    bool public = false,
    Map<String, String> annotations = const {},
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedAddress = Uri.encodeComponent(address);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/mailboxes/$encodedAddress');
    final body = {'room': room, 'queue': queue, 'public': public, 'annotations': annotations};

    final response = await httpClient.put(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update mailbox. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<MailSubmission> sendFromMailbox({required String projectId, required String address, required MailSendRequest request}) async {
    final path = ['accounts', 'projects', projectId, 'mailboxes', address, 'send'].map(Uri.encodeComponent).join('/');
    final response = await httpClient.post(
      Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$path'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(request.toJson()),
    );
    if (response.statusCode != 202) {
      throw MeshagentException.fromResponse('Failed to send email.', response);
    }
    return MailSubmission.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// GET /accounts/projects/{project_id}/mailboxes/{address}
  Future<Mailbox> getMailbox({required String projectId, required String address}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedAddress = Uri.encodeComponent(address);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/mailboxes/$encodedAddress');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Mailbox not found: $address');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get mailbox.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return Mailbox.fromJson(data["mailbox"]);
  }

  /// GET /accounts/projects/{project_id}/mailboxes
  /// Returns { "mailboxes": [ { "address","room","queue" }, ... ] }
  Future<MailboxesPage> listMailboxesPage(String projectId, {int pageSize = 100, String? continuationToken, String? filter}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final query = <String, String>{'page_size': '$pageSize'};
    if (continuationToken != null) query['continuation_token'] = continuationToken;
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/mailboxes').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to list mailboxes.', response);
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return MailboxesPage.fromJson(data);
  }

  Future<List<Mailbox>> listMailboxes(String projectId, {int pageSize = 100, String? filter}) async {
    final mailboxes = <Mailbox>[];
    String? nextToken;
    do {
      final page = await listMailboxesPage(projectId, pageSize: pageSize, continuationToken: nextToken, filter: filter);
      mailboxes.addAll(page.mailboxes);
      nextToken = page.continuationToken;
    } while (nextToken != null);
    return mailboxes;
  }

  /// GET /accounts/projects/{project_id}/rooms/{room_name}/mailboxes
  /// Returns { "mailboxes": [ { "address","room","queue" }, ... ] }
  Future<MailboxesPage> listRoomMailboxesPage({
    required String projectId,
    required String roomName,
    int count = 100,
    int offset = 0,
    String? filter,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);

    final query = <String, String>{'count': '$count', 'offset': '$offset'};
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/mailboxes').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list room mailboxes. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return MailboxesPage.fromJson(data);
  }

  Future<List<Mailbox>> listRoomMailboxes({
    required String projectId,
    required String roomName,
    int count = 100,
    int offset = 0,
    String? filter,
  }) async {
    final page = await listRoomMailboxesPage(projectId: projectId, roomName: roomName, count: count, offset: offset, filter: filter);
    return page.mailboxes;
  }

  Future<MailboxDeliveriesPage> listMailboxDeliveries({
    required String projectId,
    required String address,
    int count = 100,
    int offset = 0,
    String? status,
    String? recipient,
    String? messageId,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedAddress = Uri.encodeComponent(address);
    final query = <String, String>{'count': '$count', 'offset': '$offset'};
    if (status != null && status.trim().isNotEmpty) query['status'] = status;
    if (recipient != null && recipient.trim().isNotEmpty) query['recipient'] = recipient;
    if (messageId != null && messageId.trim().isNotEmpty) query['message_id'] = messageId;
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/mailboxes/$encodedAddress/deliveries',
    ).replace(queryParameters: query);
    final response = await httpClient.get(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list mailbox deliveries. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return MailboxDeliveriesPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<MailboxDelivery> getMailboxDelivery({required String projectId, required String address, required String deliveryId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedAddress = Uri.encodeComponent(address);
    final encodedDeliveryId = Uri.encodeComponent(deliveryId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/mailboxes/$encodedAddress/deliveries/$encodedDeliveryId');
    final response = await httpClient.get(uri);
    if (response.statusCode == 404) throw NotFoundException('Mailbox delivery not found: $deliveryId');
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get mailbox delivery. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return MailboxDelivery.fromJson(data['delivery'] as Map<String, dynamic>);
  }

  Future<MailboxDeliveryEventsPage> listMailboxDeliveryEvents({
    required String projectId,
    required String address,
    required String deliveryId,
    int count = 100,
    int offset = 0,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedAddress = Uri.encodeComponent(address);
    final encodedDeliveryId = Uri.encodeComponent(deliveryId);
    final query = <String, String>{'count': '$count', 'offset': '$offset'};
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/mailboxes/$encodedAddress/deliveries/$encodedDeliveryId/events',
    ).replace(queryParameters: query);
    final response = await httpClient.get(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list mailbox delivery events. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return MailboxDeliveryEventsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// DELETE /accounts/projects/{project_id}/mailboxes/{address}
  /// Returns {} on success.
  Future<void> deleteMailbox({required String projectId, required String address}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedAddress = Uri.encodeComponent(address);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/mailboxes/$encodedAddress');

    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete mailbox. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<CustomDomain> createCustomDomain({required String projectId, required String domain}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/custom-domains');
    final response = await httpClient.post(uri, body: jsonEncode({'domain': domain}));
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to create custom domain. Status code: ${response.statusCode}, body: ${response.body}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return CustomDomain.fromJson((data['custom_domain'] as Map).cast<String, dynamic>());
  }

  Future<CustomDomain> getCustomDomain({required String projectId, required String domain}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedDomain = Uri.encodeComponent(domain);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/custom-domains/$encodedDomain');
    final response = await httpClient.get(uri);
    if (response.statusCode == 404) throw NotFoundException('Custom domain not found: $domain');
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to get custom domain. Status code: ${response.statusCode}, body: ${response.body}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return CustomDomain.fromJson((data['custom_domain'] as Map).cast<String, dynamic>());
  }

  Future<CustomDomainsPage> listCustomDomainsPage(
    String projectId, {
    int pageSize = 100,
    String? continuationToken,
    String? filter,
    String view = 'my',
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final query = <String, String>{'page_size': '$pageSize', 'view': view};
    if (continuationToken != null) query['continuation_token'] = continuationToken;
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/custom-domains').replace(queryParameters: query);
    final response = await httpClient.get(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list custom domains. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return CustomDomainsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<CustomDomain>> listCustomDomains(String projectId, {int pageSize = 100, String? filter, String view = 'my'}) async {
    final domains = <CustomDomain>[];
    String? nextToken;
    do {
      final page = await listCustomDomainsPage(projectId, pageSize: pageSize, continuationToken: nextToken, filter: filter, view: view);
      domains.addAll(page.customDomains);
      nextToken = page.continuationToken;
    } while (nextToken != null);
    return domains;
  }

  Future<void> deleteCustomDomain({required String projectId, required String domain}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedDomain = Uri.encodeComponent(domain);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/custom-domains/$encodedDomain');
    final response = await httpClient.delete(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to delete custom domain. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  /// POST /accounts/projects/{project_id}/routes
  /// Body: { "domain", "room_name" }
  /// Returns {} on success.
  Future<void> createRoute({
    required String projectId,
    RouteSpec? spec,
    String? domain,
    String? roomName,
    String? port,
    Map<String, String> annotations = const {},
  }) async {
    spec ??= RouteSpec(
      metadata: RouteMetadata(name: domain!, annotations: annotations),
      domain: domain,
      backend: RouteBackend(room: RouteBackendTarget(name: roomName!)),
      paths: [RoutePath(targetPort: port!)],
    );
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/routes');
    final body = {'spec': spec.toJson()};

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create domain. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// PUT /accounts/projects/{project_id}/routes/{domain}
  /// Body: { "room_name" }
  /// Returns {} on success.
  Future<void> updateRoute({
    required String projectId,
    required String domain,
    RouteSpec? spec,
    String? roomName,
    String? port,
    Map<String, String> annotations = const {},
  }) async {
    spec ??= RouteSpec(
      metadata: RouteMetadata(name: domain, annotations: annotations),
      domain: domain,
      backend: RouteBackend(room: RouteBackendTarget(name: roomName!)),
      paths: [RoutePath(targetPort: port!)],
    );
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedDomain = Uri.encodeComponent(domain);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/routes/$encodedDomain');
    final body = {'spec': spec.toJson()};

    final response = await httpClient.put(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update domain. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// GET /accounts/projects/{project_id}/routes/{domain}
  Future<Route> getRoute({required String projectId, required String domain}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedDomain = Uri.encodeComponent(domain);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/routes/$encodedDomain');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Route not found: $domain');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get domain.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return Route.fromJson(data["route"] as Map<String, dynamic>);
  }

  /// GET /accounts/projects/{project_id}/routes
  /// Returns { "routes": [ { "domain","room_name" }, ... ] }
  Future<RoutesPage> listRoutesPage(String projectId, {int pageSize = 100, String? continuationToken, String? filter}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final query = <String, String>{'page_size': '$pageSize'};
    if (continuationToken != null) query['continuation_token'] = continuationToken;
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/routes').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list domains. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return RoutesPage.fromJson(data);
  }

  Future<List<Route>> listRoutes(String projectId, {int pageSize = 100, String? filter}) async {
    final routes = <Route>[];
    String? nextToken;
    do {
      final page = await listRoutesPage(projectId, pageSize: pageSize, continuationToken: nextToken, filter: filter);
      routes.addAll(page.routes);
      nextToken = page.continuationToken;
    } while (nextToken != null);
    return routes;
  }

  /// GET /accounts/projects/{project_id}/rooms/{room_name}/routes
  /// Returns { "routes": [ { "domain","room_name" }, ... ] }
  Future<RoutesPage> listRoomRoutesPage({
    required String projectId,
    required String roomName,
    int count = 100,
    int offset = 0,
    String? filter,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);

    final query = <String, String>{'count': '$count', 'offset': '$offset'};
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/routes').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list room domains. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return RoutesPage.fromJson(data);
  }

  Future<List<Route>> listRoomRoutes({
    required String projectId,
    required String roomName,
    int count = 100,
    int offset = 0,
    String? filter,
  }) async {
    final page = await listRoomRoutesPage(projectId: projectId, roomName: roomName, count: count, offset: offset, filter: filter);
    return page.routes;
  }

  /// GET /accounts/projects/{project_id}/agents/{agent_name}/routes
  Future<RoutesPage> listAgentRoutesPage({
    required String projectId,
    required String agentName,
    String? roomName,
    int count = 100,
    int offset = 0,
    String? filter,
  }) async {
    final encodedAgentName = Uri.encodeComponent(agentName);

    final query = <String, String>{'count': '$count', 'offset': '$offset'};
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    final uri = Uri.parse('${_agentsPath(projectId, roomName)}/$encodedAgentName/routes').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list agent domains. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return RoutesPage.fromJson(data);
  }

  Future<List<Route>> listAgentRoutes({
    required String projectId,
    required String agentName,
    String? roomName,
    int count = 100,
    int offset = 0,
    String? filter,
  }) async {
    final page = await listAgentRoutesPage(
      projectId: projectId,
      agentName: agentName,
      roomName: roomName,
      count: count,
      offset: offset,
      filter: filter,
    );
    return page.routes;
  }

  /// DELETE /accounts/projects/{project_id}/routes/{domain}
  /// Returns {} on success.
  Future<void> deleteRoute({required String projectId, required String domain}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedDomain = Uri.encodeComponent(domain);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/routes/$encodedDomain');

    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete domain. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<Feed> createFeed({
    required String projectId,
    required String name,
    String description = '',
    String visibility = 'private',
    bool paused = false,
    Map<String, String> annotations = const {},
    Object? messageSchema,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds');
    final body = {
      'name': name,
      'description': description,
      'visibility': visibility,
      'paused': paused,
      'annotations': annotations,
      'message_schema': messageSchema,
    };

    final response = await httpClient.post(uri, body: jsonEncode(body));
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create feed. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return Feed.fromJson(data['feed'] as Map<String, dynamic>);
  }

  Future<void> updateFeed({
    required String projectId,
    required String feedId,
    required String name,
    String description = '',
    bool paused = false,
    Map<String, String> annotations = const {},
    Object? messageSchema,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId');
    final body = {'name': name, 'description': description, 'paused': paused, 'annotations': annotations, 'message_schema': messageSchema};

    final response = await httpClient.put(uri, body: jsonEncode(body));
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update feed. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<Feed> getFeed({required String projectId, required String feedId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Feed not found: $feedId');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get feed. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return Feed.fromJson(data['feed'] as Map<String, dynamic>);
  }

  Future<FeedsPage> listFeedsPage(String projectId, {int pageSize = 100, String? continuationToken, String? filter, String? view}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final query = <String, String>{'page_size': '$pageSize'};
    if (continuationToken != null) query['continuation_token'] = continuationToken;
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    if (view != null && view.trim().isNotEmpty) query['view'] = view;
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list feeds. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return FeedsPage.fromJson(data);
  }

  Future<List<Feed>> listFeeds(String projectId, {int pageSize = 100, String? filter, String? view}) async {
    final feeds = <Feed>[];
    String? nextToken;
    do {
      final page = await listFeedsPage(projectId, pageSize: pageSize, continuationToken: nextToken, filter: filter, view: view);
      feeds.addAll(page.feeds);
      nextToken = page.continuationToken;
    } while (nextToken != null);
    return feeds;
  }

  Future<FeedsPage> listRoomFeedsPage({
    required String projectId,
    required String roomName,
    int count = 100,
    int offset = 0,
    String? filter,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final query = <String, String>{'count': '$count', 'offset': '$offset'};
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/feeds').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list room feeds. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return FeedsPage.fromJson(data);
  }

  Future<List<Feed>> listRoomFeeds({
    required String projectId,
    required String roomName,
    int count = 100,
    int offset = 0,
    String? filter,
  }) async {
    final page = await listRoomFeedsPage(projectId: projectId, roomName: roomName, count: count, offset: offset, filter: filter);
    return page.feeds;
  }

  Future<void> deleteFeed({required String projectId, required String feedId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete feed. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<void> publishFeedMessage({required String projectId, required String feedId, required Object? message}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId/messages');
    final response = await httpClient.post(uri, body: jsonEncode(message));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to publish feed message. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<void> publishFeedBatch({required String projectId, required String feedId, required List<Object?> messages}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId/messages/batch');
    final response = await httpClient.post(uri, body: jsonEncode(messages));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to publish feed messages. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<FeedSubscription> createFeedSubscription({
    required String projectId,
    required String feedId,
    required String room,
    required String path,
    String? filenameDatetimeFormat,
    Map<String, String> annotations = const {},
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId/subscriptions');
    final body = <String, Object>{'room': room, 'path': path, 'annotations': annotations};
    if (filenameDatetimeFormat != null) {
      body['filename_datetime_format'] = filenameDatetimeFormat;
    }

    final response = await httpClient.post(uri, body: jsonEncode(body));
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create feed subscription. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return FeedSubscription.fromJson(data['subscription'] as Map<String, dynamic>);
  }

  Future<void> updateFeedSubscription({
    required String projectId,
    required String feedId,
    required String subscriptionId,
    String? filenameDatetimeFormat,
    Map<String, String> annotations = const {},
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final encodedSubscriptionId = Uri.encodeComponent(subscriptionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId/subscriptions/$encodedSubscriptionId');
    final body = <String, Object>{'annotations': annotations};
    if (filenameDatetimeFormat != null) {
      body['filename_datetime_format'] = filenameDatetimeFormat;
    }

    final response = await httpClient.put(uri, body: jsonEncode(body));
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update feed subscription. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<FeedSubscription> getFeedSubscription({required String projectId, required String feedId, required String subscriptionId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final encodedSubscriptionId = Uri.encodeComponent(subscriptionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId/subscriptions/$encodedSubscriptionId');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Feed subscription not found: $subscriptionId');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get feed subscription. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return FeedSubscription.fromJson(data['subscription'] as Map<String, dynamic>);
  }

  Future<List<FeedSubscription>> listFeedSubscriptions({required String projectId, required String feedId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId/subscriptions');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list feed subscriptions. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['subscriptions'] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().map(FeedSubscription.fromJson).toList();
  }

  Future<void> deleteFeedSubscription({required String projectId, required String feedId, required String subscriptionId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedFeedId = Uri.encodeComponent(feedId);
    final encodedSubscriptionId = Uri.encodeComponent(subscriptionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/feeds/$encodedFeedId/subscriptions/$encodedSubscriptionId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete feed subscription. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<LlmLogger> createLlmLogger({
    required String projectId,
    required String destinationFeedId,
    required String filterExpression,
    bool paused = false,
    Map<String, String> annotations = const {},
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-loggers');
    final body = {
      'destination_feed_id': destinationFeedId,
      'filter_expression': filterExpression,
      'paused': paused,
      'annotations': annotations,
    };

    final response = await httpClient.post(uri, body: jsonEncode(body));
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create LLM logger. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return LlmLogger.fromJson(data['logger'] as Map<String, dynamic>);
  }

  Future<void> updateLlmLogger({
    required String projectId,
    required String loggerId,
    required String destinationFeedId,
    required String filterExpression,
    bool paused = false,
    Map<String, String> annotations = const {},
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedLoggerId = Uri.encodeComponent(loggerId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-loggers/$encodedLoggerId');
    final body = {
      'destination_feed_id': destinationFeedId,
      'filter_expression': filterExpression,
      'paused': paused,
      'annotations': annotations,
    };

    final response = await httpClient.put(uri, body: jsonEncode(body));
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update LLM logger. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<LlmLogger> getLlmLogger({required String projectId, required String loggerId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedLoggerId = Uri.encodeComponent(loggerId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-loggers/$encodedLoggerId');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('LLM logger not found: $loggerId');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get LLM logger. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return LlmLogger.fromJson(data['logger'] as Map<String, dynamic>);
  }

  Future<List<LlmLogger>> listLlmLoggers(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-loggers');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list LLM loggers. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['loggers'] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().map(LlmLogger.fromJson).toList();
  }

  Future<void> deleteLlmLogger({required String projectId, required String loggerId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedLoggerId = Uri.encodeComponent(loggerId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-loggers/$encodedLoggerId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete LLM logger. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<ProjectRepository> createRepository({
    required String projectId,
    required String name,
    String description = '',
    Map<String, String> annotations = const {},
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/repositories');
    final body = {'name': name, 'description': description, 'annotations': annotations};

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create repository. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ProjectRepository.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<ProjectRepository> updateRepository({
    required String projectId,
    required String repositoryId,
    required String name,
    String description = '',
    Map<String, String> annotations = const {},
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRepositoryId = Uri.encodeComponent(repositoryId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/repositories/$encodedRepositoryId');
    final body = {'name': name, 'description': description, 'annotations': annotations};

    final response = await httpClient.put(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update repository. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ProjectRepository.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<ProjectRepository> getRepository({required String projectId, required String repositoryId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRepositoryId = Uri.encodeComponent(repositoryId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/repositories/$encodedRepositoryId');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Repository not found: $repositoryId');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get repository. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ProjectRepository.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<MeshagentRepositoriesPage> listRepositoriesPage({
    required String projectId,
    int pageSize = 100,
    String? view,
    String? continuationToken,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/repositories',
    ).replace(queryParameters: {'page_size': '$pageSize', 'view': ?view, 'continuation_token': ?continuationToken});
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list repositories. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return MeshagentRepositoriesPage.fromJson(data);
  }

  Future<List<ProjectRepository>> listRepositories({required String projectId, String? view}) async {
    final repositories = <ProjectRepository>[];
    String? nextToken;
    do {
      final page = await listRepositoriesPage(projectId: projectId, view: view, continuationToken: nextToken);
      repositories.addAll(page.repositories);
      nextToken = page.continuationToken;
    } while (nextToken != null);
    return repositories;
  }

  Future<List<ProjectRepositoryTag>> listRepositoryTags({required String projectId, required String repositoryId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRepositoryId = Uri.encodeComponent(repositoryId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/repositories/$encodedRepositoryId/tags');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Repository not found: $repositoryId');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list repository tags. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['tags'] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().map(ProjectRepositoryTag.fromJson).toList();
  }

  Future<ProjectRepositoryImagesPage> listRepositoryImagesPage({
    required String projectId,
    required String repositoryId,
    int pageSize = 100,
    String? continuationToken,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRepositoryId = Uri.encodeComponent(repositoryId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/repositories/$encodedRepositoryId/images',
    ).replace(queryParameters: {'n': '$pageSize', 'last': ?continuationToken});
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Repository not found: $repositoryId');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list repository images. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return ProjectRepositoryImagesPage.fromJson(data);
  }

  Future<List<ProjectRepositoryImage>> listRepositoryImages({
    required String projectId,
    required String repositoryId,
    int pageSize = 100,
  }) async {
    final images = <ProjectRepositoryImage>[];
    String? continuationToken;
    do {
      final page = await listRepositoryImagesPage(
        projectId: projectId,
        repositoryId: repositoryId,
        pageSize: pageSize,
        continuationToken: continuationToken,
      );
      images.addAll(page.images);
      continuationToken = page.continuationToken;
    } while (continuationToken != null);
    return images;
  }

  Future<void> deleteRepositoryTag({required String projectId, required String repositoryId, required String tag}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRepositoryId = Uri.encodeComponent(repositoryId);
    final encodedTag = Uri.encodeComponent(tag);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/repositories/$encodedRepositoryId/tags/$encodedTag');

    final response = await httpClient.delete(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Repository tag not found: $tag');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete repository tag. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<void> updateRepositoryImageTags({
    required String projectId,
    required String repositoryId,
    required String digest,
    required List<String> tags,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRepositoryId = Uri.encodeComponent(repositoryId);
    final encodedDigest = Uri.encodeComponent(digest);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/repositories/$encodedRepositoryId/manifests/$encodedDigest/tags');

    final response = await httpClient.put(uri, headers: {'Content-Type': 'application/json'}, body: jsonEncode({'tags': tags}));

    if (response.statusCode == 404) {
      throw NotFoundException('Repository manifest not found: $digest');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update repository image tags. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<void> deleteRepositoryManifest({required String projectId, required String repositoryId, required String digest}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRepositoryId = Uri.encodeComponent(repositoryId);
    final encodedDigest = Uri.encodeComponent(digest);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/repositories/$encodedRepositoryId/manifests/$encodedDigest');

    final response = await httpClient.delete(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('Repository manifest not found: $digest');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete repository manifest. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<void> deleteRepository({required String projectId, required String repositoryId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRepositoryId = Uri.encodeComponent(repositoryId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/repositories/$encodedRepositoryId');

    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete repository. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  // Corresponds to: GET /pricing
  Future<Map<String, dynamic>> getPricing() async {
    final uri = Uri.parse('$baseUrl/pricing');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get pricing data. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  String _projectSettingsDocumentPath(String name) {
    const paths = {
      'openai': 'openai',
      'anthropic': 'anthropic',
      'otel': 'otel',
      'admission': 'admission',
      'room': 'room',
      'room_roles': 'room-roles',
      'login_branding': 'login-branding',
      'router': 'router',
    };
    final path = paths[name];
    if (path == null) {
      throw ArgumentError.value(name, 'name', 'Unsupported project settings document');
    }
    return path;
  }

  Future<void> setProjectSettingsDocument({required String projectId, required String name, required Map<String, dynamic> document}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final path = _projectSettingsDocumentPath(name);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/settings/$path');
    final response = await httpClient.put(uri, body: jsonEncode(document));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to set project settings document. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<Map<String, dynamic>?> getProjectSettingsDocument({required String projectId, required String name}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final path = _projectSettingsDocumentPath(name);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/settings/$path');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) return null;
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get project settings document. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<void> deleteProjectSettingsDocument({required String projectId, required String name}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final path = _projectSettingsDocumentPath(name);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/settings/$path');
    final response = await httpClient.delete(uri);

    if (response.statusCode == 404) return;
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete project settings document. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// Corresponds to: POST /projects/:project_id/storage/upload
  Future<void> upload({required String projectId, required String path, required Uint8List data}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/projects/$encodedProjectId/storage/upload').replace(queryParameters: {"path": path});
    final response = await httpClient.post(uri, body: data);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Request failed.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// Corresponds to: DELETE /projects/:project_id/storage/delete
  Future<void> delete({required String projectId, required String path}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/projects/$encodedProjectId/storage/delete').replace(queryParameters: {"path": path});
    final response = await httpClient.delete(uri);

    if (response.statusCode == 404) {
      throw NotFoundException("file was not found");
    }
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Request failed.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// Corresponds to: POST /projects/:project_id/storage/download
  Future<Uint8List> download({required String projectId, required String path}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/projects/$encodedProjectId/storage/download').replace(queryParameters: {"path": path});

    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException("file was not found");
    }
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Request failed.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return response.bodyBytes;
  }

  /// Corresponds to: POST /templates/render
  Future<ServiceTemplateSpec> renderTemplate({required String template, required Map<String, String> values}) async {
    final uri = Uri.parse('$baseUrl/templates/render');

    final response = await httpClient.post(uri, body: jsonEncode({"template": template, "values": values}));

    if (response.statusCode > 400) {
      throw MeshagentException(
        'Failed to render template. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    if (response.statusCode == 400) {
      throw MeshagentException(jsonDecode(response.body)["error"]);
    }

    return ServiceTemplateSpec.fromJson(jsonDecode(response.body));
  }

  /// Corresponds to: POST /mcp/discover
  Future<ServiceSpec> discoverMcpService({required String url}) async {
    final uri = Uri.parse('$baseUrl/mcp/discover');

    final response = await httpClient.post(uri, body: jsonEncode({"url": url, "format": "service"}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to discover MCP service. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceSpec.fromJson(jsonDecode(response.body));
  }

  /// Corresponds to: POST /mcp/discover
  Future<ServiceTemplateSpec> discoverMcpServiceTemplate({required String url}) async {
    final uri = Uri.parse('$baseUrl/mcp/discover');

    final response = await httpClient.post(uri, body: jsonEncode({"url": url, "format": "template"}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to discover MCP service template. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceTemplateSpec.fromJson(jsonDecode(response.body));
  }

  /// Corresponds to: POST /accounts/projects/:project_id/services
  /// Body: a ServiceSpec JSON object.
  /// Returns JSON like { "id" } on success.
  Future<ServiceSpec> createService({required String projectId, required ServiceSpec service}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/services');

    final response = await httpClient.post(uri, body: jsonEncode(_createServiceSpecJson(service)));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Request failed.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceSpec.fromJson(jsonDecode(response.body));
  }

  /// Corresponds to: POST /accounts/projects/:project_id/
  /// Body: { "environment" : \<settings\> }
  /// Returns JSON like { "id" } on success.
  Future<ServiceSpec> updateService({required String projectId, required String serviceId, required ServiceSpec service}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceId = Uri.encodeComponent(serviceId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/services/$encodedServiceId');
    final response = await httpClient.put(uri, body: jsonEncode(service.toJson()));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Request failed.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceSpec.fromJson(jsonDecode(response.body));
  }

  /// Corresponds to: PUT /accounts/projects/:project_id/rooms/:room_name/services/:service_id
  /// Body: { "template": {}, "values": { ... } }
  Future<ServiceSpec> updateServiceFromTemplate({
    required String projectId,
    required String serviceId,
    required String template,
    required Map<String, String> values,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceId = Uri.encodeComponent(serviceId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/services/$encodedServiceId');
    final response = await httpClient.put(uri, body: jsonEncode({'template': template, 'values': values}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update room service from template. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceSpec.fromJson(jsonDecode(response.body));
  }

  /// Corresponds to: POST /accounts/projects/:project_id/rooms/:room_name/services
  /// Body: { "template": {}, "values": { ... } }
  /// Returns JSON like { "id" } on success.
  Future<ServiceSpec> createServiceFromTemplate({
    required String projectId,
    required String template,
    required Map<String, String> values,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/services');
    final response = await httpClient.post(uri, body: jsonEncode({'template': template, 'values': values}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create room service from template. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceSpec.fromJson(jsonDecode(response.body));
  }

  /// --------------------------------
  /// Services (single fetch)
  /// --------------------------------

  /// GET /accounts/projects/{project_id}/services/{service_id}
  /// Returns a single Service.
  ///
  /// Note: Some servers may return the JSON as a string payload.
  /// This method handles both a Map response and a stringified JSON.
  Future<ServiceSpec> getService({required String projectId, required String serviceId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceId = Uri.encodeComponent(serviceId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/services/$encodedServiceId');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get service. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    final Map<String, dynamic> json = decoded is String ? jsonDecode(decoded) as Map<String, dynamic> : decoded as Map<String, dynamic>;

    return ServiceSpec.fromJson(json);
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/services
  /// Returns a JSON dict like: { "tokens": [ { ... }, ... ] }.
  Future<MeshagentServicesPage> listServicesPage(String projectId, {int count = 100, int offset = 0}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/services',
    ).replace(queryParameters: {'count': '$count', 'offset': '$offset'});
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list project services keys. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return MeshagentServicesPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<ServiceSpec>> listServices(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/services');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list project services keys. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['services'] as List<dynamic>? ?? [];
    return list.whereType<Map>().map((m) => ServiceSpec.fromJson(m.cast<String, dynamic>())).toList();
  }

  /// Corresponds to: DELETE /accounts/projects/{project_id}/services/{token_id}
  /// Returns 204 No Content on success (no JSON body).
  Future<void> deleteService({required String projectId, required String serviceId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceId = Uri.encodeComponent(serviceId);

    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/services/$encodedServiceId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete project service'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    // 204 No Content -> no need to parse response body.
    return;
  }

  /// Corresponds to: POST /accounts/projects/:project_id/services
  /// Body: a ServiceSpec JSON object.
  /// Returns JSON like { "id" } on success.
  Future<String> createRoomService({required String projectId, required ServiceSpec service, required String roomName}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/services');
    final response = await httpClient.post(uri, body: jsonEncode(_createServiceSpecJson(service)));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Request failed.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return jsonDecode(response.body)["id"];
  }

  /// Corresponds to: POST /accounts/projects/:project_id/rooms/:room_name/services
  /// Body: { "template": {}, "values": { ... } }
  /// Returns JSON like { "id" } on success.
  Future<ServiceSpec> createRoomServiceFromTemplate({
    required String projectId,
    required String roomName,
    required String template,
    required Map<String, String> values,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/services');
    final response = await httpClient.post(uri, body: jsonEncode({'template': template, 'values': values}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create room service from template. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceSpec.fromJson(jsonDecode(response.body));
  }

  /// Corresponds to: POST /accounts/projects/:project_id/
  /// Body: { "environment" : \<settings\> }
  /// Returns JSON like { "id" } on success.
  Future<void> updateRoomService({
    required String projectId,
    required String serviceId,
    required ServiceSpec service,
    required String roomName,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final encodedServiceId = Uri.encodeComponent(serviceId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/services/$encodedServiceId');
    final response = await httpClient.put(uri, body: jsonEncode(service.toJson()));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Request failed.'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// Corresponds to: PUT /accounts/projects/:project_id/rooms/:room_name/services/:service_id
  /// Body: { "template": {}, "values": { ... } }
  Future<ServiceSpec> updateRoomServiceFromTemplate({
    required String projectId,
    required String roomName,
    required String serviceId,
    required String template,
    required Map<String, String> values,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final encodedServiceId = Uri.encodeComponent(serviceId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/services/$encodedServiceId');
    final response = await httpClient.put(uri, body: jsonEncode({'template': template, 'values': values}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update room service from template. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceSpec.fromJson(jsonDecode(response.body));
  }

  /// --------------------------------
  /// Services (single fetch)
  /// --------------------------------

  /// GET /accounts/projects/{project_id}/services/{service_id}
  /// Returns a single Service.
  ///
  /// Note: Some servers may return the JSON as a string payload.
  /// This method handles both a Map response and a stringified JSON.
  Future<ServiceSpec> getRoomService({required String projectId, required String serviceId, required String roomName}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceId = Uri.encodeComponent(serviceId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    return _getRoomService(Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/services/$encodedServiceId'));
  }

  Future<ServiceSpec> getRoomServiceByName({required String projectId, required String serviceName, required String roomName}) {
    final path = [
      'accounts',
      'projects',
      projectId,
      'rooms',
      roomName,
      'services',
      'by-name',
      serviceName,
    ].map(Uri.encodeComponent).join('/');
    return _getRoomService(Uri.parse('$baseUrl/$path'));
  }

  Future<ServiceSpec> _getRoomService(Uri uri) async {
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get service. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    final Map<String, dynamic> json = decoded is String ? jsonDecode(decoded) as Map<String, dynamic> : decoded as Map<String, dynamic>;

    return ServiceSpec.fromJson(json);
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/services
  /// Returns a JSON dict like: { "tokens": [ { ... }, ... ] }.
  Future<MeshagentServicesPage> listRoomServicesPage({
    required String projectId,
    required String roomName,
    int count = 100,
    int offset = 0,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/services',
    ).replace(queryParameters: {'count': '$count', 'offset': '$offset'});
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list room services keys. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return MeshagentServicesPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<ServiceSpec>> listRoomServices({required String projectId, required String roomName}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/services');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list room services keys. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['services'] as List<dynamic>? ?? [];
    return list.whereType<Map>().map((m) => ServiceSpec.fromJson(m.cast<String, dynamic>())).toList();
  }

  /// Corresponds to: DELETE /accounts/projects/{project_id}/services/{token_id}
  /// Returns 204 No Content on success (no JSON body).
  Future<void> deleteRoomService({required String projectId, required String serviceId, required String roomName}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceId = Uri.encodeComponent(serviceId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/services/$encodedServiceId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete room service'
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    // 204 No Content -> no need to parse response body.
    return;
  }

  /// Corresponds to: POST /accounts/projects
  /// An optional [offerCode] is redeemed when the project is created.
  /// Returns JSON like { "id", "owner_user_id", "name" } on success.
  Future<Map<String, dynamic>> createProject(String name, {String? offerCode}) async {
    final uri = Uri.parse('$baseUrl/accounts/projects');
    final response = await httpClient.post(uri, body: _createProjectBody(name, offerCode));

    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to create project.', response);
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Creates a project and reports progress until it is ready or setup remains pending.
  /// The project record is delivered as soon as it has been created.
  Stream<ProjectCreationEvent> createProjectEvents(String name, {String? offerCode}) async* {
    final request = http.Request('POST', Uri.parse('$baseUrl/accounts/projects'))
      ..headers['Accept'] = 'text/event-stream'
      ..headers['Content-Type'] = 'application/json'
      ..body = _createProjectBody(name, offerCode);
    final response = await httpClient.send(request);
    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to create project.', await http.Response.fromStream(response));
    }
    final mediaType = response.headers['content-type']?.split(';').first.trim().toLowerCase();
    if (mediaType != 'text/event-stream') {
      // Older servers return the existing JSON response to the same POST.
      final project = jsonDecode(await response.stream.bytesToString()) as Map<String, dynamic>;
      yield ProjectCreationEvent(ProjectCreationStage.created, project: project);
      yield ProjectCreationEvent(response.statusCode == 202 ? ProjectCreationStage.pending : ProjectCreationStage.ready);
      return;
    }
    await for (final data in jsonSseEvents(response.stream)) {
      final stage = ProjectCreationStage._parse(data['stage']);
      if (stage == null) continue;
      yield ProjectCreationEvent(stage, project: stage == ProjectCreationStage.created ? data['project'] as Map<String, dynamic> : null);
      if (stage == ProjectCreationStage.ready || stage == ProjectCreationStage.pending) return;
    }
    throw MeshagentException('The project creation stream ended before setup was confirmed.');
  }

  /// Returns the creator's setup status, or null if the project status is unavailable.
  Future<ProjectCreationStage?> getProjectCreationStage(String projectId) async {
    final uri = Uri.parse('$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/creation-status');
    final response = await httpClient.get(uri);
    if (response.statusCode == 404) return null;
    if (response.statusCode >= 400) throw MeshagentException.fromResponse('Failed to check project setup.', response);
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return ProjectCreationStage._parse(data['stage']) ?? (throw const FormatException('Unknown project setup stage'));
  }

  String _createProjectBody(String name, String? offerCode) {
    final code = offerCode?.trim();
    return jsonEncode({'name': name, if (code != null && code.isNotEmpty) 'offer_code': code});
  }

  Future<void> redeemSignupOffer(String projectId, String code) async {
    await _redeemSignupOffer(projectId, code, includeCredit: false);
  }

  /// Returns the credits applied, in cents, or null after a 204 response from an older server.
  Future<int?> redeemSignupOfferWithCredit(String projectId, String code) async {
    return (await redeemSignupOfferWithDetails(projectId, code)).creditCents;
  }

  /// Applies the offer once and returns the credit and optional onboarding link.
  Future<SignupOfferRedemption> redeemSignupOfferWithDetails(String projectId, String code) {
    return _redeemSignupOffer(projectId, code, includeCredit: true);
  }

  Future<SignupOfferRedemption> _redeemSignupOffer(String projectId, String code, {required bool includeCredit}) async {
    final uri = Uri.parse('$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/signup-offer');
    final response = await httpClient.post(uri, body: jsonEncode({'code': code.trim(), if (includeCredit) 'include_credit': true}));
    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to redeem offer code.', response);
    }
    if (!includeCredit || response.statusCode == 204) return const SignupOfferRedemption();
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final url = data['call_to_action_url'];
    return SignupOfferRedemption(
      creditCents: data['credit_cents'] as int,
      callToActionUrl: url is String ? SignupOfferRedemption.parseCallToActionUrl(url) : null,
    );
  }

  /// Corresponds to: DELETE /accounts/projects/:project_id
  Future<void> deleteProject(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to remove user from project. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  /// Corresponds to: POST /accounts/projects/:project_id/users
  /// Body: { "project_id", "user_id" }
  /// Returns JSON like { "ok": true } on success.
  Future<Map<String, dynamic>> addUserToProject(
    String projectId,
    String userId, {
    List<String>? roles,
    bool? isAdmin,
    bool? isDeveloper,
    bool? canCreateRooms,
    bool? canCreateAgents,
    bool? canUseLlmProxy,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/users');

    final body = {
      'project_id': projectId,
      'user_id': userId,
      'roles':
          roles ??
          _projectRolesFromFlags(
            isAdmin: isAdmin,
            isDeveloper: isDeveloper,
            canCreateRooms: canCreateRooms,
            canCreateAgents: canCreateAgents,
            canUseLlmProxy: canUseLlmProxy,
          ),
    };

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to add user to project. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<bool> getStatus(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/status');
    final response = await httpClient.get(uri);

    final data = (jsonDecode(response.body) as Map<String, dynamic>);
    return data["enabled"] == true;
  }

  Future<Balance> getBalance(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/balance');
    final response = await httpClient.get(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to get project balance.', response);
    }

    final data = (jsonDecode(response.body) as Map<String, dynamic>);

    final lastRechargeStr = (data["last_recharge"] as String?);
    return Balance(
      balance: (data["balance"] as num).toDouble(),
      autoRechargeAmount: (data["auto_recharge_amount"] as num?)?.toDouble(),
      autoRechargeThreshhold: (data["auto_recharge_threshold"] as num?)?.toDouble(),
      lastRecharge: lastRechargeStr == null ? null : DateTime.parse(lastRechargeStr),
      monthlyBudget: (data["monthly_budget"] as num?)?.toDouble(),
      autoRechargePaused: data["auto_recharge_paused"] == true,
      autoRechargedThisMonth: (data["auto_recharged_this_month"] as num?)?.toDouble(),
    );
  }

  Future<List<Transaction>> getRecentTransactions(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/transactions');
    final response = await httpClient.get(uri);

    final data = (jsonDecode(response.body) as Map<String, dynamic>);

    List<Transaction> transactions = [];

    for (final transaction in data["transactions"]) {
      transactions.add(
        Transaction(
          id: transaction["id"],
          amount: (transaction["amount"] as num).toDouble(),
          description: transaction["description"],
          reference: transaction["reference"],
          referenceType: transaction["referenceType"],
          createdAt: DateTime.parse(transaction["created_at"]),
        ),
      );
    }

    return transactions;
  }

  Future<void> setAutoRecharge({
    required String projectId,
    required bool enabled,
    required double amount,
    required double threshold,
    double? monthlyBudget,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/recharge');
    final resp = await httpClient.post(
      uri,
      body: jsonEncode({"enabled": enabled, "amount": amount, "threshold": threshold, "monthly_budget": monthlyBudget}),
    );

    if (resp.statusCode != 200) {
      throw Exception("Unable to update autorecharge");
    }
  }

  Future<List<Map<String, dynamic>>> getUsage(
    String projectId, {
    DateTime? start,
    DateTime? end,
    String? interval,
    String? report,
    List<String>? users,
    String? room,
    String? provider,
    String? model,
    String? usageType,
    String? client,
    Map<String, String>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/usage');
    final queryParams = <String, String>{
      if (start != null) "start": start.toIso8601String(),
      if (end != null) "end": end.toIso8601String(),
      "interval": ?interval,
      "report": ?report,
      if (users != null && users.isNotEmpty) "users": users.join(","),
      if (room != null && room.trim().isNotEmpty) "room": room.trim(),
      if (provider != null && provider.trim().isNotEmpty) "provider": provider.trim(),
      if (model != null && model.trim().isNotEmpty) "model": model.trim(),
      if (usageType != null && usageType.trim().isNotEmpty) "usage_type": usageType.trim(),
      if (client != null && client.trim().isNotEmpty) "client": client.trim(),
      if (annotations != null && annotations.isNotEmpty) "annotations": jsonEncode(annotations),
    };
    final response = await httpClient.get(uri.replace(queryParameters: queryParams));

    List<Map<String, dynamic>> results = [];
    for (final map in (jsonDecode(response.body) as Map<String, dynamic>)["usage"]) {
      results.add(map);
    }

    return results;
  }

  /// Corresponds to: POST /accounts/projects/:project_id/users/:user_id
  /// Body: { "is_admin" }
  /// Returns JSON like { "ok": true } on success.
  Future<void> updateUser({
    required String projectId,
    required String userId,
    List<String>? roles,
    bool? isAdmin,
    bool? isDeveloper,
    bool? canCreateRooms,
    bool? canCreateAgents,
    bool? canUseLlmProxy,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedUserId = Uri.encodeComponent(userId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/users/$encodedUserId');
    final body = {
      'roles':
          roles ??
          _projectRolesFromFlags(
            isAdmin: isAdmin,
            isDeveloper: isDeveloper,
            canCreateRooms: canCreateRooms,
            canCreateAgents: canCreateAgents,
            canUseLlmProxy: canUseLlmProxy,
          ),
    };

    final response = await httpClient.put(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to add user to project. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  /// Corresponds to: POST /accounts/projects/:project_id/users
  /// Body: { "project_id", "user_id" }
  /// Returns JSON like { "ok": true } on success.
  Future<Map<String, dynamic>> addUserToProjectByEmail(
    String projectId,
    String email, {
    List<String>? roles,
    bool? isAdmin,
    bool? isDeveloper,
    bool? canCreateRooms,
    bool? canCreateAgents,
    bool? canUseLlmProxy,
    Uri? inviteRedirectUrl,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/users');
    final body = {
      'project_id': projectId,
      'email': email,
      'roles':
          roles ??
          _projectRolesFromFlags(
            isAdmin: isAdmin,
            isDeveloper: isDeveloper,
            canCreateRooms: canCreateRooms,
            canCreateAgents: canCreateAgents,
            canUseLlmProxy: canUseLlmProxy,
          ),
      "invite_redirect_url": ?inviteRedirectUrl?.toString(),
    };

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to add user to project. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Invites a member by email and preserves any roles they already hold.
  Future<void> inviteProjectMember({required String projectId, required String email, Uri? inviteRedirectUrl}) async {
    final uri = Uri.parse('$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/invitations');
    final response = await httpClient.post(uri, body: jsonEncode({'email': email, 'invite_redirect_url': ?inviteRedirectUrl?.toString()}));
    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to invite project member.', response);
    }
  }

  /// Corresponds to: DELETE /accounts/projects/:project_id/users
  /// Body: { "project_id", "user_id" }
  /// Returns JSON like { "ok": true } on success.
  Future<Map<String, dynamic>> removeUserFromProject(String projectId, String userId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedUserId = Uri.encodeComponent(userId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/users/$encodedUserId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to remove user from project. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Corresponds to: GET /accounts/projects/:project_id/users
  /// Returns JSON like { "users": [...] } on success.
  Future<ProjectMembersPage> getUsersInProjectPage(
    String projectId, {
    String? email,
    int pageSize = 100,
    String? continuationToken,
    String? filter,
    bool includeRoles = true,
    UserProfileView view = UserProfileView.merged,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    Uri uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/users');

    if (email != null) {
      uri = uri.replace(queryParameters: {"email": email});
    } else {
      final query = <String, String>{'page_size': '$pageSize'};
      if (continuationToken != null) query['continuation_token'] = continuationToken;
      if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
      uri = uri.replace(queryParameters: query);
    }

    if (!includeRoles) {
      uri = uri.replace(queryParameters: {...uri.queryParameters, 'include_roles': 'false'});
    }
    uri = uri.replace(queryParameters: {...uri.queryParameters, 'view': view.name});

    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to get users in project. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return ProjectMembersPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<ProjectMember>> getUsersInProject(
    String projectId, {
    String? email,
    int pageSize = 100,
    String? continuationToken,
    String? filter,
    bool includeRoles = true,
    UserProfileView view = UserProfileView.merged,
  }) async {
    final page = await getUsersInProjectPage(
      projectId,
      email: email,
      pageSize: pageSize,
      continuationToken: continuationToken,
      filter: filter,
      includeRoles: includeRoles,
      view: view,
    );
    return page.users;
  }

  /// Corresponds to: GET /accounts/profiles/:user_id
  /// Returns user profile JSON, e.g. { "id", "first_name", "last_name", "email" } on success
  /// or throws an error if not found.
  Future<Map<String, dynamic>> getUserProfile(
    String userId, {
    String? projectId,
    UserProfileView view = UserProfileView.merged,
    bool includePrivateMetadata = false,
  }) async {
    if (projectId != null && includePrivateMetadata) {
      throw ArgumentError('Private metadata is only available on your own global profile');
    }
    if (projectId == null && view == UserProfileView.project) {
      throw ArgumentError('projectId is required for the project view');
    }
    final encodedUserId = Uri.encodeComponent(userId);
    final uri = projectId == null
        ? Uri.parse(
            '$baseUrl/accounts/profiles/$encodedUserId',
          ).replace(queryParameters: includePrivateMetadata ? {'include_private_metadata': 'true'} : null)
        : Uri.parse(
            '$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/users/$encodedUserId/profile',
          ).replace(queryParameters: {'view': view.name});
    final response = await httpClient.get(uri);

    if (response.statusCode == 403) {
      throw ForbiddenException('Failed to get user profile. Status code: ${response.statusCode}, body: ${response.body}');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to get user profile.', response);
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Corresponds to: PUT /accounts/profiles/:user_id
  /// Omitted fields are preserved. Metadata and annotations replace their maps.
  /// Private metadata updates individual top-level keys. A null value removes a key.
  /// Project edits require user_profile_editor, including for your own profile.
  /// Returns JSON like { "ok": true } on success.
  Future<Map<String, dynamic>> updateUserProfile(
    String userId,
    String? firstName,
    String? lastName, {
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? privateMetadata,
    Map<String, String>? annotations,
    String? projectId,
    List<UserProfileField>? inherit,
  }) async {
    final encodedUserId = Uri.encodeComponent(userId);
    if (projectId != null && privateMetadata != null) {
      throw ArgumentError('Private metadata is only available on your own global profile');
    }
    if (projectId == null && inherit != null) {
      throw ArgumentError('projectId is required to inherit profile fields');
    }
    final uri = Uri.parse(
      projectId == null
          ? '$baseUrl/accounts/profiles/$encodedUserId'
          : '$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/users/$encodedUserId/profile',
    );
    final body = {
      'first_name': ?firstName,
      'last_name': ?lastName,
      'metadata': ?metadata,
      'private_metadata': ?privateMetadata,
      'annotations': ?annotations,
      if (inherit != null) 'inherit': inherit.map((field) => field.wireName).toList(),
    };

    final response = await httpClient.put(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to update user profile.', response);
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Corresponds to: GET /accounts/projects
  Future<UserProfilesPage> searchSysadminUsers({String? filter, int pageSize = 100, String? continuationToken}) async {
    final uri = Uri.parse(
      '$baseUrl/accounts/sysadmin/users',
    ).replace(queryParameters: {'page_size': '$pageSize', 'filter': ?filter, 'continuation_token': ?continuationToken});
    final response = await httpClient.get(uri);
    _checkProfileResponse(response);
    return UserProfilesPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> getSysadminUserProfile(String userId) async {
    final response = await httpClient.get(Uri.parse('$baseUrl/accounts/sysadmin/users/${Uri.encodeComponent(userId)}'));
    _checkProfileResponse(response);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<void> updateSysadminUserProfile(
    String userId, {
    String? firstName,
    String? lastName,
    Map<String, dynamic>? metadata,
    Map<String, String>? annotations,
  }) async {
    final response = await httpClient.put(
      Uri.parse('$baseUrl/accounts/sysadmin/users/${Uri.encodeComponent(userId)}'),
      body: jsonEncode({'first_name': ?firstName, 'last_name': ?lastName, 'metadata': ?metadata, 'annotations': ?annotations}),
    );
    _checkProfileResponse(response);
  }

  void _checkProfileResponse(http.Response response) {
    if (response.statusCode == 403) throw ForbiddenException(response.body);
    if (response.statusCode >= 400) throw MeshagentException('Profile request failed: ${response.statusCode}, ${response.body}');
  }

  /// Returns JSON like { "projects": [...] } on success.
  Future<List<Map<String, dynamic>>> listProjects() async {
    final uri = Uri.parse('$baseUrl/accounts/projects');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list projects. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return (jsonDecode(response.body)["projects"] as List).whereType<Map<String, dynamic>>().toList();
  }

  Future<List<Map<String, dynamic>>> getCurrentUserLlmProxyUsage(
    String projectId, {
    DateTime? start,
    DateTime? end,
    String? interval,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-proxy/usage');

    final queryParameters = <String, String>{
      if (start != null) "start": start.toIso8601String(),
      if (end != null) "end": end.toIso8601String(),
      "interval": ?interval,
    };

    final response = await httpClient.get(uri.replace(queryParameters: queryParameters.isEmpty ? null : queryParameters));

    if (response.statusCode == 403) {
      throw ForbiddenException(
        'User does not have LLM proxy access to this project. Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to retrieve current user LLM proxy usage. Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data["usage"] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().toList();
  }

  Future<LlmQuotaState> getCurrentUserLlmProxyQuota(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-proxy/quota');
    final response = await httpClient.get(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to retrieve current user LLM quota. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return LlmQuotaState.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<LlmQuotaDefaults> getLlmQuotaDefaults(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-quotas/defaults');
    final response = await httpClient.get(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to get LLM quota defaults. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return LlmQuotaDefaults.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<LlmQuotaDefaults> setLlmQuotaDefaults(
    String projectId, {
    required double? userMonthlyQuota,
    required double? serviceAccountMonthlyQuota,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-quotas/defaults');
    final response = await httpClient.put(
      uri,
      body: jsonEncode({'user_monthly_quota': userMonthlyQuota, 'service_account_monthly_quota': serviceAccountMonthlyQuota}),
    );
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to set LLM quota defaults. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return LlmQuotaDefaults.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Uri _llmSubjectQuotaUri(String projectId, LlmQuotaSubjectType subjectType, String subjectId, {bool reset = false}) {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedSubjectId = Uri.encodeComponent(subjectId);
    final suffix = reset ? ':reset' : '';
    return Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/llm-quotas/${subjectType.path}/$encodedSubjectId$suffix');
  }

  Future<LlmQuotaState> getLlmSubjectQuota(String projectId, LlmQuotaSubjectType subjectType, String subjectId) async {
    final response = await httpClient.get(_llmSubjectQuotaUri(projectId, subjectType, subjectId));
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to get LLM subject quota. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return LlmQuotaState.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<LlmQuotaState> setLlmSubjectQuota(String projectId, LlmQuotaSubjectType subjectType, String subjectId, double monthlyQuota) async {
    final response = await httpClient.put(
      _llmSubjectQuotaUri(projectId, subjectType, subjectId),
      body: jsonEncode({'monthly_quota': monthlyQuota}),
    );
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to set LLM subject quota. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return LlmQuotaState.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<LlmQuotaState> clearLlmSubjectQuota(String projectId, LlmQuotaSubjectType subjectType, String subjectId) async {
    final response = await httpClient.delete(_llmSubjectQuotaUri(projectId, subjectType, subjectId));
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to clear LLM subject quota. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return LlmQuotaState.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<LlmQuotaState> resetLlmSubjectQuota(String projectId, LlmQuotaSubjectType subjectType, String subjectId) async {
    final response = await httpClient.post(_llmSubjectQuotaUri(projectId, subjectType, subjectId, reset: true));
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to reset LLM subject quota. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return LlmQuotaState.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Corresponds to: GET /accounts/projects
  /// Returns JSON like { "projects": [...] } on success.
  Future<Map<String, dynamic>> getProject(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to get project.', response);
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Corresponds to: GET /accounts/projects/by-key/{project_key}
  /// Returns the project JSON on success.
  Future<Map<String, dynamic>> getProjectByKey(String projectKey) async {
    final encodedProjectKey = Uri.encodeComponent(projectKey);
    final uri = Uri.parse('$baseUrl/accounts/projects/by-key/$encodedProjectKey');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to get project by key. Status code: ${response.statusCode}, body: ${response.body}');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<ServiceAccountsPage> listServiceAccountsPage(
    String projectId, {
    int pageSize = 100,
    String? continuationToken,
    String? filter,
    String? view,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final query = <String, String>{'page_size': '$pageSize'};
    if (continuationToken != null) {
      query['continuation_token'] = continuationToken;
    }
    if (filter != null) {
      query['filter'] = filter;
    }
    if (view != null) {
      query['view'] = view;
    }
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list service accounts. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceAccountsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<AccessSubject> resolveSubject(String projectId, String email) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/subjects:resolve').replace(queryParameters: {'email': email});
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('subject not found');
    }
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to resolve subject. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return AccessSubject.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<ServiceAccount> createServiceAccount(
    String projectId,
    String name, {
    String? displayName,
    String? description,
    Map<String, dynamic>? metadata,
    Map<String, String>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts');
    final body = <String, dynamic>{'name': name};
    if (displayName != null) {
      body['display_name'] = displayName;
    }
    if (description != null) {
      body['description'] = description;
    }
    if (metadata != null) {
      body['metadata'] = metadata;
    }
    if (annotations != null) {
      body['annotations'] = annotations;
    }

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create service account. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ServiceAccount.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> updateServiceAccount(
    String projectId,
    String serviceAccountId, {
    required String name,
    String? displayName,
    String? description,
    Map<String, dynamic>? metadata,
    Map<String, String>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId');
    final body = <String, dynamic>{'name': name};
    if (displayName != null) {
      body['display_name'] = displayName;
    }
    if (description != null) {
      body['description'] = description;
    }
    if (metadata != null) {
      body['metadata'] = metadata;
    }
    if (annotations != null) {
      body['annotations'] = annotations;
    }

    final response = await httpClient.put(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update service account. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<void> deleteServiceAccount(String projectId, String serviceAccountId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete service account. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<String> mintParticipantToken(
    String projectId, {
    required String name,
    String? roomName,
    String? role,
    Map<String, dynamic>? api,
    List<Map<String, dynamic>>? grants,
    int? expiresInSeconds,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/participant-tokens');
    final body = <String, dynamic>{'name': name};
    if (expiresInSeconds != null) body['expires_in_seconds'] = expiresInSeconds;
    if (grants != null) {
      body['grants'] = grants;
    } else {
      if (roomName != null) {
        body['room_name'] = roomName;
      }
      if (role != null) {
        body['role'] = role;
      }
      if (api != null) {
        body['api'] = api;
      }
    }

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to mint participant token. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final token = payload['token'];
    if (token is! String || token.trim().isEmpty) {
      throw MeshagentException('Invalid participant token mint response');
    }
    return token;
  }

  /// Corresponds to: POST /accounts/projects/{project_id}/service-accounts/{service_account_id}/api-keys
  /// Body: { "name": "", "description": "" }
  /// Returns an Api Key.
  Future<ApiKeyInfo> createApiKey(String projectId, String serviceAccountId, String name, String description) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/api-keys');
    final body = {'name': name, 'description': description};

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create project API key. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ApiKeyInfo.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Corresponds to: DELETE /accounts/projects/{project_id}/service-accounts/{service_account_id}/api-keys/{token_id}
  /// Returns 204 No Content on success (no JSON body).
  Future<void> deleteApiKey(String projectId, String serviceAccountId, String tokenId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedTokenId = Uri.encodeComponent(tokenId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/api-keys/$encodedTokenId',
    );
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete project API key. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    // 204 No Content -> no need to parse response body.
    return;
  }

  Future<ApiKeysRevocationResult> revokeApiKeysByMsid(String projectId, String serviceAccountId, String msid) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/api-keys:revoke');
    final response = await httpClient.post(uri, body: jsonEncode({'msid': msid}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to revoke project API keys. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ApiKeysRevocationResult.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/service-accounts/{service_account_id}/api-keys
  /// Returns a JSON dict like: { "tokens": [ { ... }, ... ] }.
  Future<MeshagentApiKeysPage> listApiKeysPage(String projectId, String serviceAccountId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/api-keys');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list project API keys. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return MeshagentApiKeysPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<Map<String, dynamic>>> listApiKeys(String projectId, String serviceAccountId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/api-keys');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list project API keys. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['keys'] as List<dynamic>? ?? [];
    return list.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList();
  }

  /// Delegate only this user's secret and exact connector URL for up to ten minutes.
  Future<String> createSecretProxyCapability({required String secretId, required String url}) async {
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets:proxy-capability');
    final response = await httpClient.post(uri, body: jsonEncode({'secret_id': secretId, 'url': url}));
    if (response.statusCode != 200) {
      throw MeshagentException('Failed to authorize the selected connector. Status code: ${response.statusCode}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final token = data['token'];
    if (token is! String || !token.startsWith('msp1.')) {
      throw MeshagentException('Invalid proxy capability response');
    }
    return token;
  }

  Future<Secret> createUserSecret({
    required String projectId,
    required String name,
    String type = 'opaque',
    bool httpOnly = false,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? annotations,
  }) async {
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets');
    final response = await httpClient.post(
      uri,
      body: jsonEncode(
        _secretPayload(projectId: projectId, name: name, type: type, httpOnly: httpOnly, metadata: metadata, annotations: annotations),
      ),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to create user secret. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return Secret.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<SecretsPage> listUserSecrets({int pageSize = 100, String? continuationToken, String? filter}) async {
    final query = <String, String>{'page_size': '$pageSize'};
    if (continuationToken != null) {
      query['continuation_token'] = continuationToken;
    }
    if (filter != null) {
      query['filter'] = filter;
    }
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list user secrets. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return SecretsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<SecretsPage> searchUserSecrets({
    String? filter,
    String? name,
    String? type,
    bool? httpOnly,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? annotations,
    int pageSize = 100,
    String? continuationToken,
  }) async {
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets:search');
    final response = await httpClient.post(
      uri,
      body: jsonEncode(
        _secretSearchPayload(
          filter: filter,
          name: name,
          type: type,
          httpOnly: httpOnly,
          metadata: metadata,
          annotations: annotations,
          pageSize: pageSize,
          continuationToken: continuationToken,
        ),
      ),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to search user secrets. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return SecretsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Secret> getUserSecret(String secretId, {bool includeValue = false}) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse(
      '$baseUrl/accounts/users/me/secrets/$encodedSecretId',
    ).replace(queryParameters: includeValue ? <String, String>{'include_value': 'true'} : null);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to get user secret. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return Secret.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Secret> updateUserSecret(
    String secretId, {
    String? name,
    String? type,
    bool? httpOnly,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? annotations,
  }) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId');
    final response = await httpClient.patch(
      uri,
      body: jsonEncode(_secretPayload(name: name, type: type, httpOnly: httpOnly, metadata: metadata, annotations: annotations)),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to update user secret. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return Secret.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> deleteUserSecret(String secretId) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to delete user secret. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  Future<List<SecretVersion>> listUserSecretVersions(String secretId) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId/versions');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list user secret versions. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return SecretVersionsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>).versions;
  }

  Future<SecretVersion> createUserSecretVersion(String secretId, {required Uint8List value, bool setCurrent = true}) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId/versions');
    final response = await httpClient.post(
      uri,
      body: jsonEncode(_secretVersionPayload(value: value, setCurrent: setCurrent)),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to create user secret version. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return SecretVersion.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Uint8List> accessUserSecretVersion(String secretId, String versionId) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final encodedVersionId = Uri.encodeComponent(versionId);
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId/versions/$encodedVersionId:access');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to access user secret version. Status code: ${response.statusCode}, body: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return base64Decode(data['value_base64'] as String);
  }

  Future<void> deleteUserSecretVersion(String secretId, String versionId) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final encodedVersionId = Uri.encodeComponent(versionId);
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId/versions/$encodedVersionId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to delete user secret version. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  Future<SecretProxyAccessGrantsPage> listUserSecretProxyAccess(String secretId, {int pageSize = 100, String? continuationToken}) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final query = <String, String>{'page_size': '$pageSize'};
    if (continuationToken != null) {
      query['continuation_token'] = continuationToken;
    }
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId/access').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list user secret proxy access. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return SecretProxyAccessGrantsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> grantUserSecretProxyAccess(String secretId, String serviceAccountId) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId/access:grant-proxy');
    final response = await httpClient.post(
      uri,
      body: jsonEncode({
        'subject': {'type': 'service_account', 'id': serviceAccountId},
      }),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to grant user secret proxy access. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  Future<void> revokeUserSecretProxyAccess(String secretId, String serviceAccountId) async {
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse('$baseUrl/accounts/users/me/secrets/$encodedSecretId/access:revoke-proxy');
    final response = await httpClient.post(
      uri,
      body: jsonEncode({
        'subject': {'type': 'service_account', 'id': serviceAccountId},
      }),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to revoke user secret proxy access. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  Future<Secret> createServiceAccountSecret(
    String projectId,
    String serviceAccountId, {
    required String name,
    String type = 'opaque',
    bool httpOnly = false,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets');
    final response = await httpClient.post(
      uri,
      body: jsonEncode(_secretPayload(name: name, type: type, httpOnly: httpOnly, metadata: metadata, annotations: annotations)),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to create service account secret. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return Secret.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<SecretsPage> listServiceAccountSecrets(
    String projectId,
    String serviceAccountId, {
    int pageSize = 100,
    String? continuationToken,
    String? filter,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final query = <String, String>{'page_size': '$pageSize'};
    if (continuationToken != null) {
      query['continuation_token'] = continuationToken;
    }
    if (filter != null) {
      query['filter'] = filter;
    }
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets',
    ).replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list service account secrets. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return SecretsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<SecretsPage> searchServiceAccountSecrets(
    String projectId,
    String serviceAccountId, {
    String? filter,
    String? name,
    String? type,
    bool? httpOnly,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? annotations,
    int pageSize = 100,
    String? continuationToken,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets:search');
    final response = await httpClient.post(
      uri,
      body: jsonEncode(
        _secretSearchPayload(
          filter: filter,
          name: name,
          type: type,
          httpOnly: httpOnly,
          metadata: metadata,
          annotations: annotations,
          pageSize: pageSize,
          continuationToken: continuationToken,
        ),
      ),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to search service account secrets. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return SecretsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Secret> getServiceAccountSecret(String projectId, String serviceAccountId, String secretId, {bool includeValue = false}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets/$encodedSecretId',
    ).replace(queryParameters: includeValue ? <String, String>{'include_value': 'true'} : null);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to get service account secret. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return Secret.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Secret> updateServiceAccountSecret(
    String projectId,
    String serviceAccountId,
    String secretId, {
    String? name,
    String? type,
    bool? httpOnly,
    Map<String, dynamic>? metadata,
    Map<String, dynamic>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets/$encodedSecretId',
    );
    final response = await httpClient.patch(
      uri,
      body: jsonEncode(_secretPayload(name: name, type: type, httpOnly: httpOnly, metadata: metadata, annotations: annotations)),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to update service account secret. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return Secret.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> deleteServiceAccountSecret(String projectId, String serviceAccountId, String secretId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets/$encodedSecretId',
    );
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to delete service account secret. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  Future<List<SecretVersion>> listServiceAccountSecretVersions(String projectId, String serviceAccountId, String secretId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets/$encodedSecretId/versions',
    );
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list service account secret versions. Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return SecretVersionsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>).versions;
  }

  Future<SecretVersion> createServiceAccountSecretVersion(
    String projectId,
    String serviceAccountId,
    String secretId, {
    required Uint8List value,
    bool setCurrent = true,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets/$encodedSecretId/versions',
    );
    final response = await httpClient.post(
      uri,
      body: jsonEncode(_secretVersionPayload(value: value, setCurrent: setCurrent)),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create service account secret version. Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return SecretVersion.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Uint8List> accessServiceAccountSecretVersion(String projectId, String serviceAccountId, String secretId, String versionId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final encodedVersionId = Uri.encodeComponent(versionId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets/$encodedSecretId/versions/$encodedVersionId:access',
    );
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to access service account secret version. Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return base64Decode(data['value_base64'] as String);
  }

  Future<void> deleteServiceAccountSecretVersion(String projectId, String serviceAccountId, String secretId, String versionId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final encodedVersionId = Uri.encodeComponent(versionId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/secrets/$encodedSecretId/versions/$encodedVersionId',
    );
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete service account secret version. Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<List<Secret>> listServiceAccountPullSecrets(String projectId, String serviceAccountId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/pull-secrets');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list service account pull secrets. Status code: ${response.statusCode}, body: ${response.body}');
    }

    return SecretsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>).secrets;
  }

  Future<void> addServiceAccountPullSecret(String projectId, String serviceAccountId, String secretId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/pull-secrets/$encodedSecretId',
    );
    final response = await httpClient.put(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to add service account pull secret. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  Future<void> removeServiceAccountPullSecret(String projectId, String serviceAccountId, String secretId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedServiceAccountId = Uri.encodeComponent(serviceAccountId);
    final encodedSecretId = Uri.encodeComponent(secretId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/service-accounts/$encodedServiceAccountId/pull-secrets/$encodedSecretId',
    );
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to remove service account pull secret. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  // In Meshagent
  Future<List<PersonalSession>> listPersonalSessions() async {
    final response = await httpClient.get(Uri.parse('$baseUrl/sessions'));
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list personal sessions. Status code: ${response.statusCode}, body: ${response.body}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final sessions = data['sessions'] as List<dynamic>? ?? const [];
    return sessions.whereType<Map<String, dynamic>>().map(PersonalSession.fromJson).toList();
  }

  Future<void> revokePersonalSession(String deviceId) async {
    final response = await httpClient.delete(Uri.parse('$baseUrl/sessions/${Uri.encodeComponent(deviceId)}'));
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to revoke personal session. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  Future<List<RoomIapSession>> listRoomIapSessions(String projectId, String roomName) async {
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/rooms/${Uri.encodeComponent(roomName)}/iap-sessions',
    );
    final response = await httpClient.get(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to list room IAP sessions. Status code: ${response.statusCode}, body: ${response.body}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final sessions = data['sessions'] as List<dynamic>? ?? const [];
    return sessions.whereType<Map<String, dynamic>>().map(RoomIapSession.fromJson).toList();
  }

  Future<void> revokeRoomIapSession(String projectId, String roomName, String sessionId) async {
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/rooms/${Uri.encodeComponent(roomName)}/iap-sessions/${Uri.encodeComponent(sessionId)}',
    );
    final response = await httpClient.delete(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException('Failed to revoke room IAP session. Status code: ${response.statusCode}, body: ${response.body}');
    }
  }

  /// GET /accounts/projects/{project_id}/sessions
  /// Returns JSON: { "sessions": [ { "room_name", "started_at", "is_active" }, ... ] }
  Future<List<RoomSession>> listActiveSessions(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/sessions/active');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list active sessions. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['sessions'] as List<dynamic>? ?? [];

    return list.whereType<Map<String, dynamic>>().map(RoomSession.fromJson).toList();
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/sessions
  /// Returns a JSON dict: { "sessions": [...] }
  Future<List<RoomSession>> listRecentSessions(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/sessions');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list recent sessions. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['sessions'] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().map(RoomSession.fromJson).toList();
  }

  Future<List<RoomSession>> listRecentRoomSessions(String projectId, String roomName, {int limit = 25}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/sessions',
    ).replace(queryParameters: {'limit': '$limit'});
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list recent room sessions. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['sessions'] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().map(RoomSession.fromJson).toList();
  }

  Future<List<RoomSession>> listActiveAgentSessions(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/agents/sessions/active');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list active agent sessions. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['sessions'] as List<dynamic>? ?? [];

    return list.whereType<Map<String, dynamic>>().map(RoomSession.fromJson).toList();
  }

  Future<List<RoomSession>> listRecentAgentSessions(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/agents/sessions');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list recent agent sessions. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['sessions'] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().map(RoomSession.fromJson).toList();
  }

  Future<List<RoomSession>> listRecentSingleAgentSessions(String projectId, String agentName, {int limit = 25, String? roomName}) async {
    final encodedAgentName = Uri.encodeComponent(agentName);
    final uri = Uri.parse('${_agentsPath(projectId, roomName)}/$encodedAgentName/sessions').replace(queryParameters: {'limit': '$limit'});
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list recent agent sessions. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['sessions'] as List<dynamic>? ?? [];
    return list.whereType<Map<String, dynamic>>().map(RoomSession.fromJson).toList();
  }

  Future<String> getCreditsCheckoutUrl(
    String projectId,
    String successUrl,
    String cancelUrl,
    double quantity, {
    bool saveCard = false,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/credits');
    final body = {"quantity": quantity, "success_url": successUrl, "cancel_url": cancelUrl, if (saveCard) "save_card": true};
    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get session. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return jsonDecode(response.body)["checkout_url"];
  }

  Future<String> getCheckoutUrl(String projectId, String successUrl, String cancelUrl) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/subscription');
    final body = {"success_url": successUrl, "cancel_url": cancelUrl};
    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get session. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return jsonDecode(response.body)["checkout_url"];
  }

  /// Creates an embedded Stripe Checkout session when the server supports it.
  /// [creditCents] selects a credit purchase. Omitting it adds a payment method.
  /// [saveCard] opts in to saving the card used for a credit purchase.
  Future<({String? checkoutUrl, String? clientSecret, String? publishableKey})> createBillingCheckout({
    required String projectId,
    required String successUrl,
    required String cancelUrl,
    int? creditCents,
    bool saveCard = false,
  }) async {
    final endpoint = creditCents == null ? 'subscription' : 'credits';
    final uri = Uri.parse('$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/$endpoint');
    final response = await httpClient.post(
      uri,
      body: jsonEncode({
        'embedded': true,
        'success_url': successUrl,
        'cancel_url': cancelUrl,
        'quantity': ?creditCents,
        if (creditCents != null && saveCard) 'save_card': true,
      }),
    );
    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to start checkout.', response);
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (
      checkoutUrl: data['checkout_url'] as String?,
      clientSecret: data['client_secret'] as String?,
      publishableKey: data['publishable_key'] as String?,
    );
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/sessions/{session_id}
  /// Returns a JSON dict: {"id","room_name","created_at"}
  Future<Map<String, dynamic>> getSession(String projectId, String sessionId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedSessionId = Uri.encodeComponent(sessionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/sessions/$encodedSessionId');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('session not live: $sessionId');
    }
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get session. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return jsonDecode(response.body);
  }

  Future<Map<String, num>> getSessionParticipantCounts(String projectId, String sessionId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedSessionId = Uri.encodeComponent(sessionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/sessions/$encodedSessionId/participants');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get session participant counts. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final participants = data['participants'] as Map<String, dynamic>? ?? {};
    return {
      for (final entry in participants.entries)
        if (entry.value is num) entry.key: entry.value as num,
    };
  }

  /// Corresponds to: POST /accounts/projects/{project_id}/sessions/{session_id}/terminate
  Future<void> terminate({required String projectId, required String sessionId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedSessionId = Uri.encodeComponent(sessionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/sessions/$encodedSessionId/terminate');
    final response = await httpClient.post(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to terminate session. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/sessions/{session_id}
  /// Returns a JSON dict: {"id","room_name","created_at"}
  Future<Map<String, dynamic>> getSubscription(String projectId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/subscription');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get session. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return jsonDecode(response.body);
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/sessions/{session_id}/events
  /// Returns a JSON dict: { "events": [...] }
  Future<List<Map<String, dynamic>>> listSessionEvents(String projectId, String sessionId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedSessionId = Uri.encodeComponent(sessionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/sessions/$encodedSessionId/events');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list session events. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return (jsonDecode(response.body)["events"] as List).whereType<Map<String, dynamic>>().toList();
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/sessions/{session_id}/spans
  /// Returns a JSON dict: { "spans": [...] }
  Future<List<Map<String, dynamic>>> listSessionSpans(String projectId, String sessionId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedSessionId = Uri.encodeComponent(sessionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/sessions/$encodedSessionId/spans');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list session spans. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return (jsonDecode(response.body)["spans"] as List).whereType<Map<String, dynamic>>().toList();
  }

  /// Corresponds to: GET /accounts/projects/{project_id}/sessions/{session_id}/spans
  /// Returns a JSON dict: { "spans": [...] }
  Future<List<Map<String, dynamic>>> listSessionMetrics(String projectId, String sessionId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedSessionId = Uri.encodeComponent(sessionId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/sessions/$encodedSessionId/metrics');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list session metrics. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return (jsonDecode(response.body)["metrics"] as List).whereType<Map<String, dynamic>>().toList();
  }

  /// GET /accounts/projects/{project_id}/rooms?page_size=&offset=&order_by=&filter=
  Future<List<Room>> listRooms({
    required String projectId,
    int pageSize = 100,
    String? continuationToken,
    String? filter,
    String? view,
  }) async {
    final page = await listRoomsPage(
      projectId: projectId,
      pageSize: pageSize,
      continuationToken: continuationToken,
      filter: filter,
      view: view,
    );
    return page.rooms;
  }

  /// GET /accounts/projects/{project_id}/rooms?page_size=&continuation_token=&filter=&view=
  Future<RoomsPage> listRoomsPage({
    required String projectId,
    int pageSize = 100,
    String? filter,
    String? view,
    String? continuationToken,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final queryParameters = {'page_size': '$pageSize'};
    if (filter != null) {
      queryParameters['filter'] = filter;
    }
    if (view != null) {
      queryParameters['view'] = view;
    }
    if (continuationToken != null) {
      queryParameters['continuation_token'] = continuationToken;
    }
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms').replace(queryParameters: queryParameters);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list rooms. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return RoomsPage.fromJson(data);
  }

  /// --------------------------------
  /// Rooms
  /// --------------------------------

  /// POST /accounts/projects/{project_id}/rooms
  /// Body: { "name": "name", "if_not_exists": bool }
  /// Returns a Room on success.
  Future<Room> createRoom({
    required String projectId,
    required String name,
    bool ifNotExists = false,
    Map<String, dynamic>? metadata,
    Map<String, String>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms');
    final body = _jsonMapWithoutNulls({'name': name, 'if_not_exists': ifNotExists, 'metadata': metadata, 'annotations': annotations});
    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode == 409) {
      throw NameInUseException("The room name is already in use");
    } else if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create room. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return Room.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// GET /accounts/projects/{project_id}/rooms/{room_name}
  /// Returns a Room (404 -> NotFoundException).
  Future<Room> getRoom({required String projectId, required String name}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(name);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('room not found');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get room. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return Room.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// GET /accounts/projects/{project_id}/rooms/{room_name}/status
  Future<RoomRuntimeStatus> getRoomStatus({required String projectId, required String name}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(name);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/status');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('room not found');
    }
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get room status. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return RoomRuntimeStatus.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// GET /accounts/projects/{project_id}/rooms/{room_name}/events
  Future<List<RoomLifecycleEvent>> listRoomEvents({required String projectId, required String name, int limit = 100}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(name);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/events',
    ).replace(queryParameters: {'limit': '$limit'});
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('room not found');
    }
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list room events. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    return (payload['events'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().map(RoomLifecycleEvent.fromJson).toList();
  }

  /// PUT /accounts/projects/{project_id}/rooms/{room_id}
  /// Body: { "name": "new name" }
  Future<void> updateRoom({
    required String projectId,
    required String roomId,
    required String name,
    Map<String, dynamic>? metadata,
    Map<String, String>? annotations,
    bool? enabled,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomId = Uri.encodeComponent(roomId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomId');
    final response = await httpClient.put(
      uri,
      body: jsonEncode(_jsonMapWithoutNulls({'name': name, 'metadata': metadata, 'annotations': annotations, 'enabled': enabled})),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update room. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// DELETE /accounts/projects/{project_id}/rooms/{room_id}
  Future<void> deleteRoom({required String projectId, required String roomId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomId = Uri.encodeComponent(roomId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete room. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Uri _storageConnectionsUri(String projectId, String roomName, [String? connectionId]) => Uri.parse(
    '$baseUrl/accounts/projects/${Uri.encodeComponent(projectId)}/rooms/${Uri.encodeComponent(roomName)}/storage-connections${connectionId == null ? '' : '/${Uri.encodeComponent(connectionId)}'}',
  );

  void _checkStorageConnectionResponse(http.Response response) {
    if (response.statusCode == 409) {
      throw NameInUseException('The storage connection name is already in use');
    }
    if (response.statusCode >= 400) {
      // Never include response bodies from credential-bearing requests.
      throw MeshagentException('Storage connection request failed (HTTP ${response.statusCode})');
    }
  }

  Future<List<StorageConnection>> listRoomStorageConnections({required String projectId, required String roomName}) async {
    final response = await httpClient.get(_storageConnectionsUri(projectId, roomName));
    _checkStorageConnectionResponse(response);
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['connections'] as List<dynamic>).map((item) => StorageConnection.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<StorageConnection> createRoomStorageConnection({
    required String projectId,
    required String roomName,
    required String name,
    required StorageConnectionConfig config,
    StorageConnectionCredentials? credentials,
  }) async {
    if (config.anonymous == (credentials != null)) {
      throw ArgumentError('Anonymous access must omit credentials; authenticated access requires credentials');
    }
    if (credentials != null && config.provider != credentials.provider) throw ArgumentError('Storage credential provider mismatch');
    final response = await httpClient.post(
      _storageConnectionsUri(projectId, roomName),
      body: jsonEncode({'name': name, 'config': config.toJson(), 'credentials': credentials?.toJson()}),
    );
    _checkStorageConnectionResponse(response);
    return StorageConnection.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<StorageConnection> updateRoomStorageConnection({
    required String projectId,
    required String roomName,
    required String connectionId,
    required String name,
    required StorageConnectionConfig config,
    StorageConnectionCredentials? credentials,
  }) async {
    if (config.anonymous && credentials != null) throw ArgumentError('Anonymous access must omit credentials');
    if (credentials != null && config.provider != credentials.provider) throw ArgumentError('Storage credential provider mismatch');
    final response = await httpClient.put(
      _storageConnectionsUri(projectId, roomName, connectionId),
      body: jsonEncode({'name': name, 'config': config.toJson(), if (credentials != null) 'credentials': credentials.toJson()}),
    );
    _checkStorageConnectionResponse(response);
    return StorageConnection.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> deleteRoomStorageConnection({required String projectId, required String roomName, required String connectionId}) async {
    final response = await httpClient.delete(_storageConnectionsUri(projectId, roomName, connectionId));
    _checkStorageConnectionResponse(response);
  }

  Future<List<StorageVolume>> listRoomVolumes({required String projectId, required String roomName}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/volumes');
    final response = await httpClient.get(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list room volumes. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['volumes'] as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().map(StorageVolume.fromJson).toList();
  }

  Future<StorageVolume> createRoomVolume({
    required String projectId,
    required String roomName,
    required String name,
    String description = '',
    Map<String, dynamic>? metadata,
    String storageClass = 'standard',
    int? maxSizeMb,
    Map<String, String>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/volumes');
    final response = await httpClient.post(
      uri,
      body: jsonEncode(
        _jsonMapWithoutNulls({
          'name': name,
          'description': description,
          'metadata': metadata,
          'storage_class': storageClass,
          'max_size_mb': maxSizeMb,
          'annotations': annotations,
        }),
      ),
    );
    if (response.statusCode == 409) {
      throw NameInUseException('The storage volume name is already in use');
    }
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create room volume. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return StorageVolume.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<StorageVolume> deleteRoomVolume({required String projectId, required String roomName, required String volumeId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final encodedVolumeId = Uri.encodeComponent(volumeId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/rooms/'
      '$encodedRoomName/volumes/$encodedVolumeId',
    );
    final response = await httpClient.delete(uri);
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete room volume. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return StorageVolume.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<StorageVolume> expandRoomVolume({
    required String projectId,
    required String roomName,
    required String volumeId,
    required int maxSizeMb,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final encodedVolumeId = Uri.encodeComponent(volumeId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/rooms/'
      '$encodedRoomName/volumes/$encodedVolumeId',
    );
    final response = await httpClient.patch(uri, body: jsonEncode({'max_size_mb': maxSizeMb}));
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to expand room volume. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return StorageVolume.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Group> createGroup({
    required String projectId,
    required String name,
    Map<String, dynamic>? metadata,
    Map<String, String>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/groups');
    final body = _jsonMapWithoutNulls({'name': name, 'metadata': metadata, 'annotations': annotations});
    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode == 409) {
      throw NameInUseException("The group name is already in use");
    } else if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create group. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return Group.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Group> getGroup({required String projectId, required String groupId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedGroupId = Uri.encodeComponent(groupId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/groups/$encodedGroupId');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('group not found');
    }
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get group. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return Group.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> updateGroup({
    required String projectId,
    required String groupId,
    required String name,
    Map<String, dynamic>? metadata,
    Map<String, String>? annotations,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedGroupId = Uri.encodeComponent(groupId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/groups/$encodedGroupId');
    final body = _jsonMapWithoutNulls({'name': name, 'metadata': metadata, 'annotations': annotations});
    final response = await httpClient.put(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update group. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<void> deleteGroup({required String projectId, required String groupId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedGroupId = Uri.encodeComponent(groupId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/groups/$encodedGroupId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete group. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<GroupsPage> listGroupsPage({required String projectId, int pageSize = 50, String? continuationToken, String? filter}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/groups',
    ).replace(queryParameters: {'page_size': '$pageSize', 'continuation_token': ?continuationToken, 'filter': ?filter});
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list groups. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return GroupsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<Group>> listGroups({required String projectId, int pageSize = 50, String? continuationToken, String? filter}) async {
    final page = await listGroupsPage(projectId: projectId, pageSize: pageSize, continuationToken: continuationToken, filter: filter);
    return page.groups;
  }

  Future<void> setGroupMember({
    required String projectId,
    required String groupId,
    required AccessSubject subject,
    String role = 'member',
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedGroupId = Uri.encodeComponent(groupId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/groups/$encodedGroupId/members');
    final response = await httpClient.post(uri, body: jsonEncode({'subject': subject.toJson(), 'role': role}));

    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to set group member.', response);
    }
  }

  Future<GroupMembersPage> listGroupMembersPage({
    required String projectId,
    required String groupId,
    int pageSize = 50,
    String? continuationToken,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedGroupId = Uri.encodeComponent(groupId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/groups/$encodedGroupId/members',
    ).replace(queryParameters: {'page_size': '$pageSize', 'continuation_token': ?continuationToken});
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list group members. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return GroupMembersPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<GroupMember>> listGroupMembers({
    required String projectId,
    required String groupId,
    int pageSize = 50,
    String? continuationToken,
  }) async {
    final page = await listGroupMembersPage(
      projectId: projectId,
      groupId: groupId,
      pageSize: pageSize,
      continuationToken: continuationToken,
    );
    return page.members;
  }

  Future<void> deleteGroupMember({
    required String projectId,
    required String groupId,
    required String subjectType,
    required String subjectId,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedGroupId = Uri.encodeComponent(groupId);
    final encodedSubjectType = Uri.encodeComponent(subjectType);
    final encodedSubjectId = Uri.encodeComponent(subjectId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/groups/$encodedGroupId/members/$encodedSubjectType/$encodedSubjectId',
    );
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete group member. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  String _agentsPath(String projectId, String? roomName) {
    final project = Uri.encodeComponent(projectId);
    final room = roomName == null ? '' : '/rooms/${Uri.encodeComponent(roomName)}';
    return '$baseUrl/accounts/projects/$project$room/agents';
  }

  Future<ManagedAgent> createAgent({
    required String projectId,
    required Map<String, dynamic> configuration,
    bool ifNotExists = false,
    String? roomName,
  }) async {
    final uri = Uri.parse(_agentsPath(projectId, roomName));
    final body = {'configuration': _jsonMapWithoutNulls(configuration), 'if_not_exists': ifNotExists};
    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode == 409) {
      throw NameInUseException("The agent name is already in use");
    } else if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to create agent.', response);
    }

    return ManagedAgent.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<ManagedAgent> getAgent({required String projectId, required String name, String? roomName}) async {
    final encodedAgentName = Uri.encodeComponent(name);
    final uri = Uri.parse('${_agentsPath(projectId, roomName)}/$encodedAgentName');
    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('agent not found');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get agent. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ManagedAgent.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<AgentsPage> listAgentsPage({
    required String projectId,
    int pageSize = 100,
    String? filter,
    String? view,
    String? continuationToken,
    String? roomName,
  }) async {
    final queryParameters = {'page_size': '$pageSize'};
    if (filter != null) {
      queryParameters['filter'] = filter;
    }
    if (view != null) {
      queryParameters['view'] = view;
    }
    if (continuationToken != null) {
      queryParameters['continuation_token'] = continuationToken;
    }
    final uri = Uri.parse(_agentsPath(projectId, roomName)).replace(queryParameters: queryParameters);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list agents. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return AgentsPage.fromJson(data);
  }

  Future<List<ManagedAgent>> listAgents({
    required String projectId,
    int pageSize = 100,
    String? continuationToken,
    String? filter,
    String? view,
    String? roomName,
  }) async {
    final page = await listAgentsPage(
      projectId: projectId,
      pageSize: pageSize,
      continuationToken: continuationToken,
      filter: filter,
      view: view,
      roomName: roomName,
    );
    return page.agents;
  }

  Future<void> updateAgent({
    required String projectId,
    required String agentId,
    required Map<String, dynamic> configuration,
    String? roomName,
  }) async {
    final encodedAgentId = Uri.encodeComponent(agentId);
    final uri = Uri.parse('${_agentsPath(projectId, roomName)}/$encodedAgentId');
    final response = await httpClient.put(uri, body: jsonEncode({'configuration': _jsonMapWithoutNulls(configuration)}));

    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to update agent.', response);
    }
  }

  Future<void> deleteAgent({required String projectId, required String agentId, String? roomName}) async {
    final encodedAgentId = Uri.encodeComponent(agentId);
    final uri = Uri.parse('${_agentsPath(projectId, roomName)}/$encodedAgentId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete agent. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<AccessTestResult> testAccess({
    required String projectId,
    required AccessSubject subject,
    required AccessResource resource,
    required String relation,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/access:test');
    final response = await httpClient.post(
      uri,
      body: jsonEncode({'subject': subject.toJson(), 'resource': resource.toJson(), 'relation': relation}),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to test access. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return AccessTestResult.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<EffectiveAccess> getEffectiveAccess({
    required String projectId,
    required AccessSubject subject,
    required AccessResource resource,
    List<String>? relations,
    required List<String> roles,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/access:effective');
    final response = await httpClient.post(
      uri,
      body: jsonEncode({'subject': subject.toJson(), 'resource': resource.toJson(), 'relations': ?relations, 'roles': roles}),
    );

    if (response.statusCode >= 400) {
      throw MeshagentException.fromResponse('Failed to get effective access.', response);
    }

    return EffectiveAccess.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<AccessBindingsPage> listAccessBindingsPage({required String projectId, required AccessSubject subject}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/access:bindings');
    final response = await httpClient.post(uri, body: jsonEncode({'subject': subject.toJson()}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list access bindings. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return AccessBindingsPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<ProjectAccessGrant>> listAccessBindings({required String projectId, required AccessSubject subject}) async {
    final page = await listAccessBindingsPage(projectId: projectId, subject: subject);
    return page.accessGrants;
  }

  Future<ResourcePolicyPage> getResourcePolicyPage({
    required String projectId,
    required String resourceType,
    required String resourceId,
    int pageSize = 50,
    String? continuationToken,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedResourceType = Uri.encodeComponent(resourceType);
    final encodedResourceId = Uri.encodeComponent(resourceId);
    final uri = Uri.parse(
      '$baseUrl/accounts/projects/$encodedProjectId/iam/$encodedResourceType/$encodedResourceId/policy',
    ).replace(queryParameters: {'page_size': '$pageSize', 'continuation_token': ?continuationToken});
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get resource policy. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return ResourcePolicyPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<ProjectRoomGrant>> getResourcePolicy({
    required String projectId,
    required String resourceType,
    required String resourceId,
    int pageSize = 50,
    String? continuationToken,
  }) async {
    final grants = <ProjectRoomGrant>[];
    var nextToken = continuationToken;
    do {
      final page = await getResourcePolicyPage(
        projectId: projectId,
        resourceType: resourceType,
        resourceId: resourceId,
        pageSize: pageSize,
        continuationToken: nextToken,
      );
      grants.addAll(page.accessGrants);
      nextToken = page.continuationToken;
    } while (nextToken != null);
    return grants;
  }

  Future<void> grantResourcePolicy({
    required String projectId,
    required String resourceType,
    required String resourceId,
    required AccessSubject subject,
    required List<String> roles,
    Uri? inviteRedirectUrl,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedResourceType = Uri.encodeComponent(resourceType);
    final encodedResourceId = Uri.encodeComponent(resourceId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/iam/$encodedResourceType/$encodedResourceId/policy:grant');
    final body = {'subject': subject.toJson(), 'roles': roles, 'invite_redirect_url': ?inviteRedirectUrl?.toString()};
    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to grant resource policy. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<void> revokeResourcePolicy({
    required String projectId,
    required String resourceType,
    required String resourceId,
    required AccessSubject subject,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedResourceType = Uri.encodeComponent(resourceType);
    final encodedResourceId = Uri.encodeComponent(resourceId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/iam/$encodedResourceType/$encodedResourceId/policy:revoke');
    final response = await httpClient.post(uri, body: jsonEncode({'subject': subject.toJson()}));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to revoke resource policy. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  Future<AgentConnectionInfo> connectAgent({required String projectId, required String agentName, String? email, String? roomName}) async {
    final encodedAgentName = Uri.encodeComponent(agentName);
    final uri = Uri.parse('${_agentsPath(projectId, roomName)}/$encodedAgentName/connect');
    final response = await httpClient.post(uri, body: jsonEncode({'email': ?email}));

    if (response.statusCode >= 400) {
      if (response.statusCode == 404) {
        throw NotFoundException('Agent not found');
      }

      throw MeshagentException(
        'Failed to connect agent. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return AgentConnectionInfo.fromJson(jsonDecode(response.body));
  }

  Future<LlmDelegation> connectLlm({
    required String projectId,
    required AccessSubject subject,
    required String maxBudget,
    List<LlmProvider>? providers,
    List<String>? models,
    int? expiresInSeconds,
  }) async {
    final uri = Uri.parse('$baseUrl/llm/connect');
    final providerNames = providers?.map((provider) => provider.wireName).toList();
    final response = await httpClient.post(
      uri,
      headers: {'Meshagent-Project-Id': projectId, 'Content-Type': 'application/json'},
      body: jsonEncode({
        'subject': subject.toJson(),
        'max_budget': maxBudget,
        'providers': ?providerNames,
        'models': ?models,
        'expires_in_seconds': ?expiresInSeconds,
      }),
    );
    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to connect LLM delegation. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return LlmDelegation.fromJson((jsonDecode(response.body) as Map).cast<String, dynamic>());
  }

  /// POST /accounts/projects/{project_id}/rooms/{room_name}/connect
  /// Body: {}
  /// Returns { "jwt", "room_name", "project_id", "room_url" } on success.
  Future<RoomConnectionInfo> connectRoom({required String projectId, required String roomName, String? client, String? email}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/connect');
    final response = await httpClient.post(uri, body: jsonEncode({'client': client, 'email': ?email}));

    if (response.statusCode >= 400) {
      final parsed = _parseErrorResponseBody(response.body);
      if (response.statusCode == 423 || parsed.code == 'room_disabled') {
        throw RoomDisabledException(
          parsed.message ?? 'This room is currently disabled.',
          statusCode: response.statusCode,
          errorCode: parsed.code ?? 'room_disabled',
        );
      }
      if (response.statusCode == 404) {
        throw NotFoundException('Room not found');
      }

      throw MeshagentException(
        'Failed to connect room. '
        'Status code: ${response.statusCode}, body: ${response.body}',
        statusCode: response.statusCode,
        errorCode: parsed.code,
        errorMessage: parsed.message,
      );
    }

    return RoomConnectionInfo.fromJson(jsonDecode(response.body));
  }

  /// GET /oauth/provider/list
  /// Returns a list of OAuth providers.
  Future<List<AuthProvider>> listOAuthProviders() async {
    final uri = Uri.parse('$baseUrl/oauth/provider/list');
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list OAuth providers. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final list = decoded['providers'] as List<dynamic>? ?? const [];
    return list.whereType<Map<String, dynamic>>().map(AuthProvider.fromJson).toList();
  }

  /// POST /accounts/projects/{project_id}/oauth/clients
  /// Body: { grant_types, response_types, redirect_uris, scope, metadata? }
  /// Returns the newly created OAuthClient (often includes client_secret).
  Future<OAuthClient> createOAuthClient(
    String projectId, {
    required List<String> grantTypes,
    required List<String> responseTypes,
    required List<String> redirectUris,
    required String scope,
    Map<String, dynamic>? metadata,
    String? serviceAccountId,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/oauth/clients');
    final body = <String, dynamic>{
      'grant_types': grantTypes,
      'response_types': responseTypes,
      'redirect_uris': redirectUris,
      'scope': scope,
      'metadata': metadata ?? <String, dynamic>{},
      'service_account_id': ?serviceAccountId,
    };

    final response = await httpClient.post(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to create OAuth client. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return OAuthClient.fromJson(jsonDecode(response.body)["client"]);
  }

  /// PUT /accounts/projects/{project_id}/oauth/clients/{client_id}
  /// Body: any subset of { grant_types, response_types, redirect_uris, scope, metadata }
  /// Returns a small status JSON (e.g., { "ok": true }).
  Future<Map<String, dynamic>> updateOAuthClient(
    String projectId,
    String clientId, {
    List<String>? grantTypes,
    List<String>? responseTypes,
    List<String>? redirectUris,
    String? scope,
    Map<String, dynamic>? metadata,
    String? serviceAccountId,
  }) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedClientId = Uri.encodeComponent(clientId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/oauth/clients/$encodedClientId');

    final body = <String, dynamic>{};
    if (grantTypes != null) body['grant_types'] = grantTypes;
    if (responseTypes != null) body['response_types'] = responseTypes;
    if (redirectUris != null) body['redirect_uris'] = redirectUris;
    if (scope != null) body['scope'] = scope;
    if (metadata != null) body['metadata'] = metadata;
    if (serviceAccountId != null) body['service_account_id'] = serviceAccountId;

    final response = await httpClient.put(uri, body: jsonEncode(body));

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to update OAuth client. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// GET /accounts/projects/{project_id}/oauth/clients
  /// Returns a list of OAuthClient (no secrets).
  Future<OAuthClientsPage> listOAuthClientsPage(String projectId, {int count = 100, int offset = 0, String? filter}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final query = <String, String>{'count': '$count', 'offset': '$offset'};
    if (filter != null && filter.trim().isNotEmpty) query['filter'] = filter;
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/oauth/clients').replace(queryParameters: query);
    final response = await httpClient.get(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to list OAuth clients. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return OAuthClientsPage.fromJson(decoded);
  }

  Future<List<OAuthClient>> listOAuthClients(String projectId, {int count = 100, int offset = 0, String? filter}) async {
    final page = await listOAuthClientsPage(projectId, count: count, offset: offset, filter: filter);
    return page.clients;
  }

  /// GET /accounts/projects/{project_id}/oauth/clients/{client_id}
  /// Returns one OAuthClient (no secret). 404 -> NotFoundException.
  Future<OAuthClient> getOAuthClient(String projectId, String clientId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedClientId = Uri.encodeComponent(clientId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/oauth/clients/$encodedClientId');

    final response = await httpClient.get(uri);

    if (response.statusCode == 404) {
      throw NotFoundException('oauth client not found');
    }

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to get OAuth client. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }

    return OAuthClient.fromJson(jsonDecode(response.body));
  }

  /// DELETE /accounts/projects/{project_id}/oauth/clients/{client_id}
  /// Returns 204 No Content on success.
  Future<void> deleteOAuthClient(String projectId, String clientId) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedClientId = Uri.encodeComponent(clientId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/oauth/clients/$encodedClientId');
    final response = await httpClient.delete(uri);

    if (response.statusCode >= 400) {
      throw MeshagentException(
        'Failed to delete OAuth client. '
        'Status code: ${response.statusCode}, body: ${response.body}',
      );
    }
  }

  /// POST /accounts/projects/{project_id}/rooms/{room_name}/scheduled-tasks
  /// Returns { "task_id" }
  Future<String> createScheduledTask({required String projectId, required String roomName, required ScheduledTaskSpec spec}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedRoomName = Uri.encodeComponent(roomName);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/rooms/$encodedRoomName/scheduled-tasks');
    final body = _CreateScheduledTaskRequest(spec: spec).toJson();
    final resp = await httpClient.post(uri, body: jsonEncode(body));

    if (resp.statusCode >= 400) {
      // mirror your python client’s "ensure_success" style
      throw MeshagentException('Failed to create scheduled task. Status code: ${resp.statusCode}, body: ${resp.body}');
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final tid = data['task_id'];

    if (tid is! String) {
      throw MeshagentException('Invalid create scheduled task response: missing "task_id"');
    }

    return tid;
  }

  /// PUT /accounts/projects/{project_id}/scheduled-tasks/{task_id}
  Future<void> updateScheduledTask({required String projectId, required String taskId, required ScheduledTaskSpec spec}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedTaskId = Uri.encodeComponent(taskId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/scheduled-tasks/$encodedTaskId');
    final body = _UpdateScheduledTaskRequest(spec: spec).toJson();

    final resp = await httpClient.put(uri, body: jsonEncode(body));

    if (resp.statusCode >= 400) {
      throw MeshagentException('Failed to update scheduled task. Status code: ${resp.statusCode}, body: ${resp.body}');
    }
  }

  /// DELETE /accounts/projects/{project_id}/scheduled-tasks/{task_id}
  /// Returns 204 or {} on success.
  Future<void> deleteScheduledTask({required String projectId, required String taskId}) async {
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedTaskId = Uri.encodeComponent(taskId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/scheduled-tasks/$encodedTaskId');

    final resp = await httpClient.delete(uri);

    if (resp.statusCode >= 400) {
      throw MeshagentException('Failed to delete scheduled task. Status code: ${resp.statusCode}, body: ${resp.body}');
    }
  }

  /// Lists scheduled tasks. Project-wide lists use continuation tokens and can opt in to a total count.
  Future<ScheduledTasksPage> listScheduledTasksPage({
    required String projectId,
    String? roomId,
    String? taskId,
    bool? active,
    int pageSize = 100,
    int offset = 0,
    String? continuationToken,
    String? filter,
    bool includeTotal = false,
  }) async {
    final qp = <String, String>{'page_size': '$pageSize'};
    if (roomId != null) {
      qp['room_id'] = roomId;
      qp['offset'] = '$offset';
    } else if (continuationToken != null) {
      qp['continuation_token'] = continuationToken;
    }
    if (taskId != null) qp['task_id'] = taskId;
    if (active != null) qp['active'] = active ? 'true' : 'false';
    if (filter != null && filter.trim().isNotEmpty) qp['filter'] = filter;
    if (roomId == null && includeTotal) qp['include_total'] = 'true';

    final encodedProjectId = Uri.encodeComponent(projectId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/scheduled-tasks').replace(queryParameters: qp);

    final resp = await httpClient.get(uri);

    if (resp.statusCode >= 400) {
      throw MeshagentException('Failed to list scheduled tasks. Status code: ${resp.statusCode}, body: ${resp.body}');
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final tasksRaw = decoded['tasks'];

    if (tasksRaw is! List) {
      throw MeshagentException("Invalid scheduled-tasks payload: expected 'tasks' to be a list");
    }

    return ScheduledTasksPage.fromJson(decoded);
  }

  Future<List<ScheduledTask>> listScheduledTasks({
    required String projectId,
    String? roomId,
    String? taskId,
    bool? active,
    int pageSize = 100,
    int offset = 0,
    String? continuationToken,
    String? filter,
  }) async {
    final page = await listScheduledTasksPage(
      projectId: projectId,
      roomId: roomId,
      taskId: taskId,
      active: active,
      pageSize: pageSize,
      offset: offset,
      continuationToken: continuationToken,
      filter: filter,
    );
    return page.tasks;
  }

  Future<ScheduledTaskRunsPage> listScheduledTaskRunsPage({
    required String projectId,
    required String taskId,
    int limit = 100,
    int offset = 0,
  }) async {
    final qp = <String, String>{'limit': '$limit', 'offset': '$offset'};
    final encodedProjectId = Uri.encodeComponent(projectId);
    final encodedTaskId = Uri.encodeComponent(taskId);
    final uri = Uri.parse('$baseUrl/accounts/projects/$encodedProjectId/scheduled-tasks/$encodedTaskId/runs').replace(queryParameters: qp);

    final resp = await httpClient.get(uri);

    if (resp.statusCode >= 400) {
      throw MeshagentException('Failed to list scheduled task runs. Status code: ${resp.statusCode}, body: ${resp.body}');
    }

    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final runsRaw = decoded['runs'];

    if (runsRaw is! List) {
      throw MeshagentException("Invalid scheduled-task-runs payload: expected 'runs' to be a list");
    }

    return ScheduledTaskRunsPage.fromJson(decoded);
  }

  Future<List<ScheduledTaskRun>> listScheduledTaskRuns({
    required String projectId,
    required String taskId,
    int limit = 100,
    int offset = 0,
  }) async {
    final page = await listScheduledTaskRunsPage(projectId: projectId, taskId: taskId, limit: limit, offset: offset);
    return page.runs;
  }
}

class OAuthClient {
  final String clientId;
  final String? clientSecret; // present on create responses
  final List<String> grantTypes;
  final List<String> responseTypes;
  final List<String> redirectUris;
  final String scope;
  final String projectId;
  final Map<String, dynamic> metadata;
  final String? serviceAccountId;

  OAuthClient({
    required this.clientId,
    this.clientSecret,
    required this.grantTypes,
    required this.responseTypes,
    required this.redirectUris,
    required this.scope,
    required this.projectId,
    required this.metadata,
    this.serviceAccountId,
  });

  factory OAuthClient.fromJson(Map<String, dynamic> json) => OAuthClient(
    clientId: json['client_id'] as String,
    clientSecret: json['client_secret'] as String?, // may be absent
    grantTypes: (json['grant_types'] as List?)?.cast<String>() ?? const [],
    responseTypes: (json['response_types'] as List?)?.cast<String>() ?? const [],
    redirectUris: (json['redirect_uris'] as List?)?.cast<String>() ?? const [],
    scope: (json['scope'] as String?) ?? '',
    projectId: (json['project_id'] as String?) ?? '',
    metadata: (json['metadata'] as Map?)?.cast<String, dynamic>() ?? const {},
    serviceAccountId: json['service_account_id'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'client_id': clientId,
    if (clientSecret != null) 'client_secret': clientSecret,
    'grant_types': grantTypes,
    'response_types': responseTypes,
    'redirect_uris': redirectUris,
    'scope': scope,
    'project_id': projectId,
    'metadata': metadata,
    'service_account_id': ?serviceAccountId,
  };
}

class OAuthClientsPage {
  final List<OAuthClient> clients;
  final int total;

  OAuthClientsPage({required this.clients, required this.total});

  factory OAuthClientsPage.fromJson(Map<String, dynamic> json) {
    final list = json['clients'] as List<dynamic>? ?? [];
    return OAuthClientsPage(
      clients: list.whereType<Map<String, dynamic>>().map(OAuthClient.fromJson).toList(),
      total: _parseInt(json['total']),
    );
  }
}

int _parseInt(dynamic value) {
  return value is int
      ? value
      : value is num
      ? value.toInt()
      : value is String
      ? int.tryParse(value) ?? 0
      : 0;
}

List<String> _projectRolesFromFlags({
  bool? isAdmin,
  bool? isDeveloper,
  bool? canCreateRooms,
  bool? canCreateAgents,
  bool? canUseLlmProxy,
  bool? canCreateMailboxes,
  bool? canCreateRoutes,
  bool? canCreateScheduledTasks,
}) {
  return [
    'member',
    if (isAdmin == true) 'admin',
    if (isDeveloper == true) 'developer',
    if (canCreateRooms == true) 'room_creator',
    if (canCreateAgents == true) 'agent_creator',
    if (canCreateMailboxes == true) 'mailbox_creator',
    if (canCreateRoutes == true) 'route_creator',
    if (canCreateScheduledTasks == true) 'scheduled_task_creator',
    if (canUseLlmProxy == true) 'llm_proxy_user',
  ];
}

String resourceRoleFromApiScope(ApiScope scope) {
  if (scope.admin != null) return 'admin';
  if (scope.developer != null || scope.tunnels != null) return 'developer';
  return 'operator';
}

class Room {
  const Room({required this.name, required this.id, required this.metadata, required this.annotations, this.enabled = true});

  final String name;
  final String id;
  final Map<String, dynamic> metadata;
  final Map<String, String> annotations;
  final bool enabled;

  static Room fromJson(Map<String, dynamic> json) {
    return Room(
      id: json["id"],
      name: json["name"],
      metadata: (json["metadata"] as Map?)?.cast<String, dynamic>() ?? {},
      annotations: (json["annotations"] as Map?)?.cast<String, String>() ?? {},
      enabled: json["enabled"] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {"name": name, "id": id, "metadata": metadata, "annotations": annotations, "enabled": enabled};
}

class RoomRuntimeStatus {
  const RoomRuntimeStatus({required this.status, this.allocatedAt, this.runningForSeconds});

  final String status;
  final DateTime? allocatedAt;
  final int? runningForSeconds;

  bool get isAllocated => status == 'Allocated';

  factory RoomRuntimeStatus.fromJson(Map<String, dynamic> json) => RoomRuntimeStatus(
    status: json['status'] as String,
    allocatedAt: json['allocated_at'] == null ? null : DateTime.parse(json['allocated_at'] as String),
    runningForSeconds: (json['running_for_seconds'] as num?)?.toInt(),
  );
}

class RoomLifecycleEvent {
  const RoomLifecycleEvent({
    required this.id,
    required this.roomName,
    required this.type,
    required this.message,
    required this.createdAt,
    this.sessionId,
    this.severity,
  });

  final String id;
  final String roomName;
  final String? sessionId;
  final String type;
  final String message;
  final String? severity;
  final DateTime createdAt;

  factory RoomLifecycleEvent.fromJson(Map<String, dynamic> json) => RoomLifecycleEvent(
    id: json['id'] as String,
    roomName: json['room_name'] as String,
    sessionId: json['session_id'] as String?,
    type: json['type'] as String,
    message: json['message'] as String,
    severity: json['severity'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}

class StorageVolume {
  const StorageVolume({
    required this.id,
    required this.roomId,
    required this.name,
    required this.subpath,
    required this.description,
    required this.metadata,
    required this.annotations,
    required this.provisioned,
    required this.createdAt,
    required this.updatedAt,
    this.storageClass = 'standard',
    this.maxSizeMb,
    this.phase = 'pending',
    this.reconcileError,
  });

  final String id;
  final String roomId;
  final String name;
  final String subpath;
  final String description;
  final Map<String, dynamic> metadata;
  final Map<String, String> annotations;
  final String storageClass;
  final int? maxSizeMb;
  final String phase;
  final bool provisioned;
  final String? reconcileError;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory StorageVolume.fromJson(Map<String, dynamic> json) => StorageVolume(
    id: json['id'] as String,
    roomId: json['room_id'] as String,
    name: json['name'] as String,
    subpath: json['subpath'] as String,
    description: json['description'] as String? ?? '',
    metadata: (json['metadata'] as Map?)?.cast<String, dynamic>() ?? {},
    annotations: (json['annotations'] as Map?)?.cast<String, String>() ?? {},
    storageClass: json['storage_class'] as String? ?? 'standard',
    maxSizeMb: (json['max_size_mb'] as num?)?.toInt(),
    phase: json['phase'] as String? ?? 'pending',
    provisioned: json['provisioned'] as bool? ?? false,
    reconcileError: json['reconcile_error'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'room_id': roomId,
    'name': name,
    'subpath': subpath,
    'description': description,
    'metadata': metadata,
    'annotations': annotations,
    'storage_class': storageClass,
    'max_size_mb': maxSizeMb,
    'phase': phase,
    'provisioned': provisioned,
    'reconcile_error': reconcileError,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };
}

class RoomsPage {
  final List<Room> rooms;
  final int total;
  final String? continuationToken;

  RoomsPage({required this.rooms, required this.total, this.continuationToken});

  factory RoomsPage.fromJson(Map<String, dynamic> json) {
    final list = json['rooms'] as List<dynamic>? ?? [];
    final rooms = list.whereType<Map<String, dynamic>>().map(Room.fromJson).toList();
    return RoomsPage(
      rooms: rooms,
      total: json.containsKey('total') ? _parseInt(json['total']) : rooms.length,
      continuationToken: json['continuation_token'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'rooms': rooms.map((room) => room.toJson()).toList(),
    'total': total,
    'continuation_token': ?continuationToken,
  };
}

class ManagedAgent {
  const ManagedAgent({required this.name, required this.id, required this.configuration, this.roomId});

  final String name;
  final String id;
  final Map<String, dynamic> configuration;
  final String? roomId;
  @Deprecated('Pass name and roomName to Meshagent.agent instead.')
  String get filesName => roomId == null ? name : '~$id';

  static ManagedAgent fromJson(Map<String, dynamic> json) {
    return ManagedAgent(
      id: json["id"],
      name: json["name"],
      roomId: json["room_id"] as String?,
      configuration: (json["configuration"] as Map?)?.cast<String, dynamic>() ?? {},
    );
  }

  Map<String, dynamic> toJson() => {"name": name, "id": id, "configuration": configuration, "room_id": ?roomId};
}

class AgentsPage {
  final List<ManagedAgent> agents;
  final int total;
  final String? continuationToken;

  AgentsPage({required this.agents, required this.total, this.continuationToken});

  factory AgentsPage.fromJson(Map<String, dynamic> json) {
    final list = json['agents'] as List<dynamic>? ?? [];
    final agents = list.whereType<Map<String, dynamic>>().map(ManagedAgent.fromJson).toList();
    return AgentsPage(
      agents: agents,
      total: json.containsKey('total') ? _parseInt(json['total']) : agents.length,
      continuationToken: json['continuation_token'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'agents': agents.map((agent) => agent.toJson()).toList(),
    'total': total,
    'continuation_token': ?continuationToken,
  };
}

enum UserProfileView { project, user, merged }

enum UserProfileField {
  firstName('first_name'),
  lastName('last_name'),
  metadata('metadata'),
  annotations('annotations');

  const UserProfileField(this.wireName);
  final String wireName;
}

class UserProfilesPage {
  const UserProfilesPage({required this.users, this.continuationToken});
  final List<UserProfile> users;
  final String? continuationToken;

  factory UserProfilesPage.fromJson(Map<String, dynamic> json) => UserProfilesPage(
    users: (json['users'] as List).map((user) => UserProfile.fromJson(user as Map<String, dynamic>)).toList(),
    continuationToken: json['continuation_token'] as String?,
  );
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    this.firstName,
    this.lastName,
    this.metadata = const {},
    this.annotations = const {},
  });
  final String id;
  final String email;
  final String? firstName;
  final String? lastName;
  final Map<String, dynamic> metadata;
  final Map<String, String> annotations;

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: json['id'] as String,
    email: json['email'] as String,
    firstName: json['first_name'] as String?,
    lastName: json['last_name'] as String?,
    metadata: (json['metadata'] as Map?)?.cast<String, dynamic>() ?? {},
    annotations: (json['annotations'] as Map?)?.cast<String, String>() ?? {},
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'first_name': firstName,
    'last_name': lastName,
    'metadata': metadata,
    'annotations': annotations,
  };
}

class ProjectMembersPage {
  final List<ProjectMember> users;
  final String? continuationToken;

  ProjectMembersPage({required this.users, this.continuationToken});

  factory ProjectMembersPage.fromJson(Map<String, dynamic> json) {
    final list = json['users'] as List<dynamic>? ?? [];
    return ProjectMembersPage(
      users: list.whereType<Map<String, dynamic>>().map(ProjectMember.fromJson).toList(),
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class ProjectMember {
  final String id;
  final String email;
  final String? firstName;
  final String? lastName;
  final Map<String, dynamic> metadata;
  final Map<String, String> annotations;
  final List<String> directRoles;

  const ProjectMember({
    required this.id,
    required this.email,
    this.firstName,
    this.lastName,
    this.metadata = const {},
    this.annotations = const {},
    List<String>? directRoles,
  }) : directRoles = directRoles ?? const [];

  factory ProjectMember.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map?)?.cast<String, dynamic>() ?? json;
    final directRoles = (json['direct_roles'] as List? ?? json['roles'] as List? ?? const []).whereType<String>().toList();
    return ProjectMember(
      id: user['id'] as String? ?? '',
      email: user['email'] as String? ?? '',
      firstName: user['first_name'] as String?,
      lastName: user['last_name'] as String?,
      metadata: (user['metadata'] as Map?)?.cast<String, dynamic>() ?? {},
      annotations: (user['annotations'] as Map?)?.cast<String, String>() ?? {},
      directRoles: directRoles,
    );
  }

  Map<String, dynamic> toJson() => {
    'user': {
      'id': id,
      'email': email,
      if (firstName != null) 'first_name': firstName,
      if (lastName != null) 'last_name': lastName,
      'metadata': metadata,
      'annotations': annotations,
    },
    'direct_roles': directRoles,
  };
}

class AccessSubject {
  final String type;
  final String id;
  final String? name;
  final String? firstName;
  final String? lastName;
  final String? email;
  final String? objectType;
  final String? relation;

  const AccessSubject({
    required this.type,
    this.id = '',
    this.name,
    this.firstName,
    this.lastName,
    this.email,
    this.objectType,
    this.relation,
  });

  factory AccessSubject.fromJson(Map<String, dynamic> json) {
    return AccessSubject(
      type: json['type'] as String,
      id: json['id'] as String? ?? '',
      name: json['name'] as String?,
      firstName: json['first_name'] as String?,
      lastName: json['last_name'] as String?,
      email: json['email'] as String?,
      objectType: json['object_type'] as String?,
      relation: json['relation'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    if (id.isNotEmpty) 'id': id,
    if (name != null) 'name': name,
    if (firstName != null) 'first_name': firstName,
    if (lastName != null) 'last_name': lastName,
    if (email != null) 'email': email,
    if (objectType != null) 'object_type': objectType,
    if (relation != null) 'relation': relation,
  };
}

enum LlmProvider {
  openai,
  anthropic;

  String get wireName => name;
}

class LlmDelegation {
  const LlmDelegation({
    required this.id,
    required this.token,
    required this.expiresAt,
    required this.projectId,
    required this.delegator,
    required this.subject,
    required this.maxBudget,
    this.providers,
    this.models,
  });

  factory LlmDelegation.fromJson(Map<String, dynamic> json) => LlmDelegation(
    id: json['id'] as String,
    token: json['token'] as String,
    expiresAt: DateTime.parse(json['expires_at'] as String),
    projectId: json['project_id'] as String,
    delegator: AccessSubject.fromJson((json['delegator'] as Map).cast<String, dynamic>()),
    subject: AccessSubject.fromJson((json['subject'] as Map).cast<String, dynamic>()),
    maxBudget: json['max_budget'] as String,
    providers: (json['providers'] as List?)?.whereType<String>().map((value) => LlmProvider.values.byName(value)).toList(),
    models: (json['models'] as List?)?.whereType<String>().toList(),
  );

  final String id;
  final String token;
  final DateTime expiresAt;
  final String projectId;
  final AccessSubject delegator;
  final AccessSubject subject;
  final List<LlmProvider>? providers;
  final List<String>? models;
  final String maxBudget;
}

class AccessResource {
  final String type;
  final String id;
  final String? name;
  final Map<String, dynamic>? metadata;
  final Map<String, String>? annotations;

  const AccessResource({required this.type, required this.id, this.name, this.metadata, this.annotations});

  factory AccessResource.fromJson(Map<String, dynamic> json) {
    return AccessResource(
      type: json['type'] as String,
      id: json['id'] as String,
      name: json['name'] as String?,
      metadata: (json['metadata'] as Map?)?.cast<String, dynamic>(),
      annotations: (json['annotations'] as Map?)?.cast<String, String>(),
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'id': id,
    if (name != null) 'name': name,
    if (metadata != null) 'metadata': metadata,
    if (annotations != null) 'annotations': annotations,
  };
}

class AccessTestResult {
  final bool allowed;
  final AccessResource? resource;
  final AccessSubject? subject;
  final String? relation;

  const AccessTestResult({required this.allowed, this.resource, this.subject, this.relation});

  factory AccessTestResult.fromJson(Map<String, dynamic> json) {
    return AccessTestResult(
      allowed: json['allowed'] == true,
      resource: json['resource'] is Map ? AccessResource.fromJson((json['resource'] as Map).cast<String, dynamic>()) : null,
      subject: json['subject'] is Map ? AccessSubject.fromJson((json['subject'] as Map).cast<String, dynamic>()) : null,
      relation: json['relation'] as String?,
    );
  }
}

class EffectiveAccess {
  final AccessResource resource;
  final AccessSubject subject;
  final List<String> effectiveRoles;
  final Map<String, bool> capabilities;

  const EffectiveAccess({required this.resource, required this.subject, required this.effectiveRoles, required this.capabilities});

  factory EffectiveAccess.fromJson(Map<String, dynamic> json) {
    return EffectiveAccess(
      resource: AccessResource.fromJson((json['resource'] as Map).cast<String, dynamic>()),
      subject: AccessSubject.fromJson((json['subject'] as Map).cast<String, dynamic>()),
      effectiveRoles: (json['effective_roles'] as List? ?? const []).whereType<String>().toList(),
      capabilities: (json['capabilities'] as Map? ?? const {}).map((key, value) => MapEntry(key.toString(), value == true)),
    );
  }
}

class Group {
  final String id;
  final String name;
  final String? displayName;
  final String? email;
  final Map<String, dynamic> metadata;
  final Map<String, String> annotations;

  const Group({required this.id, required this.name, this.displayName, this.email, this.metadata = const {}, this.annotations = const {}});

  factory Group.fromJson(Map<String, dynamic> json) {
    final metadata = (json['metadata'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    return Group(
      id: json['id'] as String,
      name: json['name'] as String,
      displayName: _jsonString(metadata['display_name']) ?? _jsonString(metadata['name']) ?? json['display_name'] as String?,
      email: json['email'] as String?,
      metadata: metadata,
      annotations: (json['annotations'] as Map?)?.cast<String, String>() ?? const {},
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (displayName != null) 'display_name': displayName,
    if (email != null) 'email': email,
    'metadata': metadata,
    'annotations': annotations,
  };
}

class GroupsPage {
  final List<Group> groups;
  final String? continuationToken;

  const GroupsPage({required this.groups, this.continuationToken});

  factory GroupsPage.fromJson(Map<String, dynamic> json) {
    final list = json['groups'] as List<dynamic>? ?? [];
    return GroupsPage(
      groups: list.whereType<Map<String, dynamic>>().map(Group.fromJson).toList(),
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class GroupMember {
  final AccessSubject subject;
  final List<String> directRoles;

  const GroupMember({required this.subject, List<String>? directRoles}) : directRoles = directRoles ?? const [];

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    return GroupMember(
      subject: AccessSubject.fromJson((json['subject'] as Map).cast<String, dynamic>()),
      directRoles: (json['direct_roles'] as List? ?? const []).whereType<String>().toList(),
    );
  }
}

class ServiceAccount {
  final String id;
  final String projectId;
  final String key;
  final String name;
  final String? displayName;
  final String? email;
  final String description;
  final Map<String, dynamic> metadata;
  final Map<String, String> annotations;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? createdByUserId;

  const ServiceAccount({
    required this.id,
    required this.projectId,
    required this.key,
    required this.name,
    this.displayName,
    this.email,
    this.description = '',
    this.metadata = const {},
    this.annotations = const {},
    this.createdAt,
    this.updatedAt,
    this.createdByUserId,
  });

  factory ServiceAccount.fromJson(Map<String, dynamic> json) {
    final metadata = (json['metadata'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    return ServiceAccount(
      id: json['id'] as String,
      projectId: json['project_id'] as String,
      key: json['key'] as String? ?? json['name'] as String,
      name: json['name'] as String,
      displayName: _jsonString(metadata['display_name']) ?? _jsonString(metadata['name']) ?? json['display_name'] as String?,
      email: json['email'] as String?,
      description: json['description'] as String? ?? '',
      metadata: metadata,
      annotations: (json['annotations'] as Map?)?.cast<String, String>() ?? const {},
      createdAt: json['created_at'] is String ? DateTime.tryParse(json['created_at'] as String) : null,
      updatedAt: json['updated_at'] is String ? DateTime.tryParse(json['updated_at'] as String) : null,
      createdByUserId: json['created_by_user_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'project_id': projectId,
    'key': key,
    'name': name,
    if (displayName != null) 'display_name': displayName,
    if (email != null) 'email': email,
    'description': description,
    'metadata': metadata,
    'annotations': annotations,
    if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
    if (createdByUserId != null) 'created_by_user_id': createdByUserId,
  };
}

class ServiceAccountsPage {
  final List<ServiceAccount> serviceAccounts;
  final String? continuationToken;

  const ServiceAccountsPage({required this.serviceAccounts, this.continuationToken});

  factory ServiceAccountsPage.fromJson(Map<String, dynamic> json) {
    final list = json['service_accounts'] as List<dynamic>? ?? [];
    return ServiceAccountsPage(
      serviceAccounts: list.whereType<Map<String, dynamic>>().map(ServiceAccount.fromJson).toList(),
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class GroupMembersPage {
  final List<GroupMember> members;
  final String? continuationToken;

  const GroupMembersPage({required this.members, this.continuationToken});

  factory GroupMembersPage.fromJson(Map<String, dynamic> json) {
    final list = json['members'] as List<dynamic>? ?? [];
    return GroupMembersPage(
      members: list.whereType<Map<String, dynamic>>().map(GroupMember.fromJson).toList(),
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class ProjectAccessGrant {
  final AccessResource resource;
  final AccessSubject subject;
  final List<String> directRoles;

  ProjectAccessGrant({required this.resource, required this.subject, List<String>? directRoles}) : directRoles = directRoles ?? const [];

  factory ProjectAccessGrant.fromJson(Map<String, dynamic> json) {
    return ProjectAccessGrant(
      resource: AccessResource.fromJson((json['resource'] as Map).cast<String, dynamic>()),
      subject: AccessSubject.fromJson((json['subject'] as Map).cast<String, dynamic>()),
      directRoles: (json['direct_roles'] as List? ?? const []).whereType<String>().toList(),
    );
  }

  Map<String, dynamic> toJson() => {'resource': resource.toJson(), 'subject': subject.toJson(), 'direct_roles': directRoles};
}

class AccessBindingsPage {
  final List<ProjectAccessGrant> accessGrants;
  final String? continuationToken;

  AccessBindingsPage({required this.accessGrants, this.continuationToken});

  factory AccessBindingsPage.fromJson(Map<String, dynamic> json) {
    final list = json['access_grants'] as List<dynamic>? ?? [];
    return AccessBindingsPage(
      accessGrants: list.whereType<Map<String, dynamic>>().map(ProjectAccessGrant.fromJson).toList(),
      continuationToken: json['continuation_token'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'access_grants': accessGrants.map((grant) => grant.toJson()).toList(),
    'continuation_token': ?continuationToken,
  };
}

class ResourcePolicyPage {
  final AccessResource resource;
  final List<ProjectRoomGrant> accessGrants;
  final String? continuationToken;

  const ResourcePolicyPage({required this.resource, required this.accessGrants, this.continuationToken});

  factory ResourcePolicyPage.fromJson(Map<String, dynamic> json) {
    final list = json['access_grants'] as List<dynamic>? ?? [];
    return ResourcePolicyPage(
      resource: AccessResource.fromJson((json['resource'] as Map).cast<String, dynamic>()),
      accessGrants: list.whereType<Map<String, dynamic>>().map(ProjectRoomGrant.fromJson).toList(),
      continuationToken: json['continuation_token'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'resource': resource.toJson(),
    'access_grants': accessGrants.map((grant) => grant.toJson()).toList(),
    'continuation_token': ?continuationToken,
  };
}

class ProjectRoomGrant {
  final AccessResource resource;
  final AccessSubject subject;
  final List<String> directRoles;

  ProjectRoomGrant({required this.resource, required this.subject, List<String>? directRoles}) : directRoles = directRoles ?? const [];

  Room get room => Room(
    id: resource.id,
    name: resource.name ?? resource.id,
    metadata: resource.metadata ?? const {},
    annotations: resource.annotations ?? const {},
  );
  String get userId => subject.id;
  ApiScope get permissions {
    const fileRoles = {'files_list', 'files_read', 'files_write', 'files_delete', 'files_presign'};
    const runtimeRoles = {'guest', 'viewer', 'site_user', 'operator', 'developer', 'admin'};
    if (directRoles.any(fileRoles.contains) && !directRoles.any(runtimeRoles.contains)) return ApiScope();
    if (directRoles.contains('admin')) return ApiScope.full();
    if (directRoles.contains('developer')) return ApiScope.full();
    return ApiScope.userDefault();
  }

  factory ProjectRoomGrant.fromJson(Map<String, dynamic> json) {
    return ProjectRoomGrant(
      resource: AccessResource.fromJson((json['resource'] as Map).cast<String, dynamic>()),
      subject: AccessSubject.fromJson((json['subject'] as Map).cast<String, dynamic>()),
      directRoles: (json['direct_roles'] as List? ?? const []).whereType<String>().toList(),
    );
  }

  Map<String, dynamic> toJson() => {'resource': resource.toJson(), 'subject': subject.toJson(), 'direct_roles': directRoles};
}

/// A simple custom exception to denote HTTP errors.
class MeshagentException implements Exception {
  final String message;
  final int? statusCode;
  final String? errorCode;
  final String? errorMessage;

  MeshagentException(this.message, {this.statusCode, this.errorCode, this.errorMessage});

  factory MeshagentException.fromResponse(String message, http.Response response) {
    final parsed = _parseErrorResponseBody(response.body);
    return MeshagentException(
      '$message Status code: ${response.statusCode}, body: ${response.body}',
      statusCode: response.statusCode,
      errorCode: parsed.code,
      errorMessage: parsed.message,
    );
  }

  String get displayMessage => errorMessage ?? message;

  @override
  String toString() => 'HttpException: $message';
}

class NotFoundException extends MeshagentException {
  NotFoundException(super.message);
}

class NameInUseException extends MeshagentException {
  NameInUseException(super.message);
}

class RoomDisabledException extends MeshagentException {
  RoomDisabledException(super.message, {super.statusCode, super.errorCode});
}

class ForbiddenException extends MeshagentException {
  ForbiddenException(super.message);
}

class ApiKeysRevocationResult {
  ApiKeysRevocationResult({required this.revoked});

  final List<String> revoked;

  static ApiKeysRevocationResult fromJson(Map<String, dynamic> json) {
    return ApiKeysRevocationResult(revoked: ((json['revoked'] as List?) ?? const []).map((item) => item.toString()).toList());
  }
}

class ApiKeyInfo {
  ApiKeyInfo({required this.id, required this.name, this.description, required this.value, required this.serviceAccountId});

  final String id;
  final String name;
  final String? description;
  final String value;
  final String serviceAccountId;

  static ApiKeyInfo fromJson(Map<String, dynamic> json) {
    return ApiKeyInfo(
      id: json["id"],
      name: json["name"],
      description: json["description"],
      value: json["value"],
      serviceAccountId: json["service_account_id"],
    );
  }
}

class Secret {
  Secret({
    required this.id,
    required this.projectId,
    this.ownerUserId,
    this.ownerServiceAccountId,
    this.createdByUserId,
    this.createdByServiceAccountId,
    required this.type,
    required this.name,
    required this.httpOnly,
    required this.metadata,
    required this.annotations,
    this.currentVersionId,
    this.valueBase64,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String projectId;
  final String? ownerUserId;
  final String? ownerServiceAccountId;
  final String? createdByUserId;
  final String? createdByServiceAccountId;
  final String type;
  final String name;
  final bool httpOnly;
  final Map<String, dynamic> metadata;
  final Map<String, dynamic> annotations;
  final String? currentVersionId;
  final String? valueBase64;
  final DateTime createdAt;
  final DateTime updatedAt;

  static Secret fromJson(Map<String, dynamic> json) {
    return Secret(
      id: json['id'] as String,
      projectId: json['project_id'] as String,
      ownerUserId: json['owner_user_id'] as String?,
      ownerServiceAccountId: json['owner_service_account_id'] as String?,
      createdByUserId: json['created_by_user_id'] as String?,
      createdByServiceAccountId: json['created_by_service_account_id'] as String?,
      type: json['type'] as String,
      name: json['name'] as String,
      httpOnly: json['http_only'] as bool? ?? false,
      metadata: (json['metadata'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{},
      annotations: (json['annotations'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{},
      currentVersionId: json['current_version_id'] as String?,
      valueBase64: json['value_base64'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class SecretVersion {
  SecretVersion({
    required this.id,
    required this.secretId,
    required this.version,
    this.valueSha256,
    this.createdByUserId,
    this.createdByServiceAccountId,
    required this.createdAt,
  });

  final String id;
  final String secretId;
  final int version;
  final String? valueSha256;
  final String? createdByUserId;
  final String? createdByServiceAccountId;
  final DateTime createdAt;

  static SecretVersion fromJson(Map<String, dynamic> json) {
    return SecretVersion(
      id: json['id'] as String,
      secretId: json['secret_id'] as String,
      version: json['version'] as int,
      valueSha256: json['value_sha256'] as String?,
      createdByUserId: json['created_by_user_id'] as String?,
      createdByServiceAccountId: json['created_by_service_account_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class SecretsPage {
  SecretsPage({required this.secrets, this.continuationToken});

  final List<Secret> secrets;
  final String? continuationToken;

  static SecretsPage fromJson(Map<String, dynamic> json) {
    return SecretsPage(
      secrets: ((json['secrets'] as List?) ?? const [])
          .whereType<Map>()
          .map((item) => Secret.fromJson(item.cast<String, dynamic>()))
          .toList(),
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

class SecretVersionsPage {
  SecretVersionsPage({required this.versions});

  final List<SecretVersion> versions;

  static SecretVersionsPage fromJson(Map<String, dynamic> json) {
    return SecretVersionsPage(
      versions: ((json['versions'] as List?) ?? const [])
          .whereType<Map>()
          .map((item) => SecretVersion.fromJson(item.cast<String, dynamic>()))
          .toList(),
    );
  }
}

class SecretProxyAccessGrant {
  SecretProxyAccessGrant({required this.subject, required this.roles});

  final AccessSubject subject;
  final List<String> roles;

  static SecretProxyAccessGrant fromJson(Map<String, dynamic> json) {
    return SecretProxyAccessGrant(
      subject: AccessSubject.fromJson((json['subject'] as Map).cast<String, dynamic>()),
      roles: ((json['roles'] as List?) ?? const []).map((item) => item.toString()).toList(),
    );
  }
}

class SecretProxyAccessGrantsPage {
  SecretProxyAccessGrantsPage({required this.accessGrants, this.continuationToken});

  final List<SecretProxyAccessGrant> accessGrants;
  final String? continuationToken;

  static SecretProxyAccessGrantsPage fromJson(Map<String, dynamic> json) {
    return SecretProxyAccessGrantsPage(
      accessGrants: ((json['access_grants'] as List?) ?? const [])
          .whereType<Map>()
          .map((item) => SecretProxyAccessGrant.fromJson(item.cast<String, dynamic>()))
          .toList(),
      continuationToken: json['continuation_token'] as String?,
    );
  }
}

/// REST resources bound to one room.
class RoomRestClient {
  RoomRestClient._(this._api, this.name, this.projectId, this._participantToken, this._participantTokenProvider) {
    if ((name == null) != (projectId == null)) {
      throw ArgumentError('Provide both a project ID and a room name, or omit both');
    }
    if (name != null) {
      _restComponent(name!);
      _restComponent(projectId!);
    }
  }

  final Meshagent _api;
  final String? name;
  final String? projectId;
  final String? _participantToken;
  final AccessTokenProvider? _participantTokenProvider;
  (String, Future<(String, int)>)? _connection;

  String get _url {
    final base = _api.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final roomName = name;
    final project = projectId;
    return roomName == null || project == null
        ? '$base/.well-known/meshagent/room'
        : '$base/projects/${Uri.encodeComponent(project)}/rooms/${Uri.encodeComponent(roomName)}';
  }

  (String, String) _named() {
    final roomName = name;
    final project = projectId;
    if (roomName == null || project == null) throw StateError('This operation requires a named room on the MeshAgent API');
    return (project, roomName);
  }

  ManagedAgentRestClient agent(String agentName) {
    final (project, roomName) = _named();
    return _api.agent(projectId: project, name: agentName, roomName: roomName);
  }

  late final TargetFilesClient files = _files();

  TargetFilesClient _files() {
    if (projectId == null) return _api._siteFiles(FilesTargetKind.room);
    final (project, roomName) = _named();
    return _api._files.forRoom(projectId: project, roomName: roomName);
  }

  Future<String?> _configuredToken() async => _participantTokenProvider == null ? _participantToken : _participantTokenProvider.getToken();

  Future<http.StreamedResponse> _sendData(http.BaseRequest request) async {
    final participant = await _configuredToken();
    if (participant != null) return _api._httpClient.sendWithToken(request, participant);
    return projectId == null ? _api._httpClient.sendWithoutToken(request) : _api._httpClient.send(request);
  }

  late final DatasetsClient datasets = DatasetsClient.http(
    RoomDataHttpBackend(roomUrl: _url, collection: RoomDataCollection.datasets, send: _sendData),
  );
  late final SqliteClient sqlite = SqliteClient.http(
    RoomDataHttpBackend(roomUrl: _url, collection: RoomDataCollection.sqlite, send: _sendData),
  );

  Future<Room> get() {
    final (project, roomName) = _named();
    return _api.getRoom(projectId: project, name: roomName);
  }

  Future<RoomRuntimeStatus> status() {
    final (project, roomName) = _named();
    return _api.getRoomStatus(projectId: project, name: roomName);
  }

  Future<void> update({String? name, Map<String, dynamic>? metadata, Map<String, String>? annotations, bool? enabled}) async {
    final (project, roomName) = _named();
    await _api.updateRoom(
      projectId: project,
      roomId: (await get()).id,
      name: name ?? roomName,
      metadata: metadata,
      annotations: annotations,
      enabled: enabled,
    );
  }

  Future<void> delete() async {
    final (project, _) = _named();
    await _api.deleteRoom(projectId: project, roomId: (await get()).id);
  }

  Future<RoomConnectionInfo> connect({String? client, String? email}) {
    final (project, roomName) = _named();
    return _api.connectRoom(projectId: project, roomName: roomName, client: client, email: email);
  }

  Future<List<RoomLifecycleEvent>> listEvents({int limit = 100}) {
    final (project, roomName) = _named();
    return _api.listRoomEvents(projectId: project, name: roomName, limit: limit);
  }

  Future<List<RoomSession>> listSessions({int limit = 25}) {
    final (project, roomName) = _named();
    return _api.listRecentRoomSessions(project, roomName, limit: limit);
  }

  Future<List<RoomIapSession>> listIapSessions() {
    final (project, roomName) = _named();
    return _api.listRoomIapSessions(project, roomName);
  }

  Future<void> revokeIapSession(String sessionId) {
    final (project, roomName) = _named();
    return _api.revokeRoomIapSession(project, roomName, sessionId);
  }

  Future<List<Mailbox>> listMailboxes({int count = 100, int offset = 0, String? filter}) {
    final (project, resourceName) = _named();
    return _api.listRoomMailboxes(projectId: project, roomName: resourceName, count: count, offset: offset, filter: filter);
  }

  Future<MailboxesPage> listMailboxesPage({int count = 100, int offset = 0, String? filter}) {
    final (project, resourceName) = _named();
    return _api.listRoomMailboxesPage(projectId: project, roomName: resourceName, count: count, offset: offset, filter: filter);
  }

  Future<List<Route>> listRoutes({int count = 100, int offset = 0, String? filter}) {
    final (project, resourceName) = _named();
    return _api.listRoomRoutes(projectId: project, roomName: resourceName, count: count, offset: offset, filter: filter);
  }

  Future<RoutesPage> listRoutesPage({int count = 100, int offset = 0, String? filter}) {
    final (project, resourceName) = _named();
    return _api.listRoomRoutesPage(projectId: project, roomName: resourceName, count: count, offset: offset, filter: filter);
  }

  Future<List<Feed>> listFeeds({int count = 100, int offset = 0, String? filter}) {
    final (project, resourceName) = _named();
    return _api.listRoomFeeds(projectId: project, roomName: resourceName, count: count, offset: offset, filter: filter);
  }

  Future<FeedsPage> listFeedsPage({int count = 100, int offset = 0, String? filter}) {
    final (project, resourceName) = _named();
    return _api.listRoomFeedsPage(projectId: project, roomName: resourceName, count: count, offset: offset, filter: filter);
  }

  Future<String> createService({required ServiceSpec service}) {
    final (project, resourceName) = _named();
    return _api.createRoomService(projectId: project, service: service, roomName: resourceName);
  }

  Future<void> updateService({required String serviceId, required ServiceSpec service}) {
    final (project, resourceName) = _named();
    return _api.updateRoomService(projectId: project, serviceId: serviceId, service: service, roomName: resourceName);
  }

  Future<void> deleteService({required String serviceId}) {
    final (project, resourceName) = _named();
    return _api.deleteRoomService(projectId: project, serviceId: serviceId, roomName: resourceName);
  }

  Future<ServiceSpec> getService({required String serviceId}) {
    final (project, resourceName) = _named();
    return _api.getRoomService(projectId: project, serviceId: serviceId, roomName: resourceName);
  }

  Future<ServiceSpec> getServiceByName({required String serviceName}) {
    final (project, resourceName) = _named();
    return _api.getRoomServiceByName(projectId: project, roomName: resourceName, serviceName: serviceName);
  }

  Future<ServiceSpec> createServiceFromTemplate({required String template, required Map<String, String> values}) {
    final (project, resourceName) = _named();
    return _api.createRoomServiceFromTemplate(projectId: project, roomName: resourceName, template: template, values: values);
  }

  Future<ServiceSpec> updateServiceFromTemplate({
    required String serviceId,
    required String template,
    required Map<String, String> values,
  }) {
    final (project, resourceName) = _named();
    return _api.updateRoomServiceFromTemplate(
      projectId: project,
      roomName: resourceName,
      serviceId: serviceId,
      template: template,
      values: values,
    );
  }

  Future<List<ServiceSpec>> listServices() {
    final (project, resourceName) = _named();
    return _api.listRoomServices(projectId: project, roomName: resourceName);
  }

  Future<MeshagentServicesPage> listServicesPage({int count = 100, int offset = 0}) {
    final (project, resourceName) = _named();
    return _api.listRoomServicesPage(projectId: project, roomName: resourceName, count: count, offset: offset);
  }

  Future<List<Map<String, dynamic>>> listServiceTelemetry({required String serviceId, required ServiceTelemetrySignal signal}) {
    final (project, resourceName) = _named();
    return _api.listServiceTelemetry(projectId: project, serviceId: serviceId, signal: signal, roomName: resourceName);
  }

  Future<List<StorageConnection>> listStorageConnections() {
    final (project, resourceName) = _named();
    return _api.listRoomStorageConnections(projectId: project, roomName: resourceName);
  }

  Future<StorageConnection> createStorageConnection({
    required String name,
    required StorageConnectionConfig config,
    StorageConnectionCredentials? credentials,
  }) {
    final (project, resourceName) = _named();
    return _api.createRoomStorageConnection(
      projectId: project,
      roomName: resourceName,
      name: name,
      config: config,
      credentials: credentials,
    );
  }

  Future<StorageConnection> updateStorageConnection({
    required String connectionId,
    required String name,
    required StorageConnectionConfig config,
    StorageConnectionCredentials? credentials,
  }) {
    final (project, resourceName) = _named();
    return _api.updateRoomStorageConnection(
      projectId: project,
      roomName: resourceName,
      connectionId: connectionId,
      name: name,
      config: config,
      credentials: credentials,
    );
  }

  Future<void> deleteStorageConnection({required String connectionId}) {
    final (project, resourceName) = _named();
    return _api.deleteRoomStorageConnection(projectId: project, roomName: resourceName, connectionId: connectionId);
  }

  Future<List<StorageVolume>> listVolumes() {
    final (project, resourceName) = _named();
    return _api.listRoomVolumes(projectId: project, roomName: resourceName);
  }

  Future<StorageVolume> createVolume({
    required String name,
    String description = '',
    Map<String, dynamic>? metadata,
    String storageClass = 'standard',
    int? maxSizeMb,
    Map<String, String>? annotations,
  }) {
    final (project, resourceName) = _named();
    return _api.createRoomVolume(
      projectId: project,
      roomName: resourceName,
      name: name,
      description: description,
      metadata: metadata,
      storageClass: storageClass,
      maxSizeMb: maxSizeMb,
      annotations: annotations,
    );
  }

  Future<StorageVolume> deleteVolume({required String volumeId}) {
    final (project, resourceName) = _named();
    return _api.deleteRoomVolume(projectId: project, roomName: resourceName, volumeId: volumeId);
  }

  Future<StorageVolume> expandVolume({required String volumeId, required int maxSizeMb}) {
    final (project, resourceName) = _named();
    return _api.expandRoomVolume(projectId: project, roomName: resourceName, volumeId: volumeId, maxSizeMb: maxSizeMb);
  }

  Future<String> createScheduledTask({required ScheduledTaskSpec spec}) {
    final (project, resourceName) = _named();
    return _api.createScheduledTask(projectId: project, roomName: resourceName, spec: spec);
  }

  Future<String?> _participantCredential() async {
    final configured = await _configuredToken();
    if (configured != null || projectId == null) return configured;
    final accountToken = await _api._httpClient.tokenProvider.getToken();
    final current = _connection;
    if (current != null && current.$1 == accountToken) {
      final (token, expiry) = await current.$2;
      if (expiry > DateTime.now().millisecondsSinceEpoch + 15000) return token;
    }
    if (identical(_connection, current) || _connection?.$1 != accountToken) {
      _connection = (accountToken, _connectToken());
    }
    final pending = _connection!;
    try {
      return (await pending.$2).$1;
    } catch (_) {
      if (identical(_connection, pending)) _connection = null;
      rethrow;
    }
  }

  Future<(String, int)> _connectToken() async {
    final token = (await connect()).jwt;
    var expiry = 0;
    final segments = token.split('.');
    if (segments.length == 3) {
      try {
        final claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(segments[1]))));
        if (claims is Map && claims['exp'] is num) expiry = (claims['exp'] as num).toInt() * 1000;
      } on FormatException {
        // An unreadable expiration prevents caching, but does not prevent sending the credential.
      }
    }
    return (token, expiry);
  }

  Future<String?> _toolkitCredential() async =>
      await _configuredToken() ?? (projectId == null ? null : await _api._httpClient.tokenProvider.getToken());

  Future<List<RoomToolkitDescription>> listToolkits() async => _api._listToolkits(Uri.parse('$_url/toolkits'), await _toolkitCredential());

  RoomToolkitRestClient toolkit(String name) => RoomToolkitRestClient._(this, name);

  RoomQueueRestClient queue(String name) => RoomQueueRestClient._(this, name);
}

String _restComponent(String value) {
  if (value.isEmpty || value == '.' || value == '..') throw ArgumentError('A valid resource name is required');
  return Uri.encodeComponent(value);
}

enum RoomToolkitTransport { sse, websocket, http }

class RoomToolkitRestClient {
  RoomToolkitRestClient._(this._room, this.name);

  final RoomRestClient _room;
  final String name;

  Future<ToolCallOutput> invoke(String tool, ToolInput input, {RoomToolkitTransport? transport, bool? websocket}) async {
    final uri = Uri.parse('${_room._url}/toolkits/${_restComponent(name)}/tools/${_restComponent(tool)}');
    return _room._api._invokeToolkit(
      uri,
      await _room._toolkitCredential(),
      input,
      websocket: transport == null ? websocket : transport == RoomToolkitTransport.websocket,
      nativeHttp: transport == RoomToolkitTransport.http,
    );
  }
}

class RoomQueueRestClient {
  RoomQueueRestClient._(this._room, this.name);

  final RoomRestClient _room;
  final String name;

  Future<void> send(Map<String, dynamic> message) async {
    final request = http.Request('POST', Uri.parse('${_room._url}/queues/${_restComponent(name)}'))
      ..followRedirects = false
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(message);
    final response = await http.Response.fromStream(await _room._api._sendToolkit(request, await _room._participantCredential()));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MeshagentException.fromResponse('Queue message failed.', response);
    }
  }
}

class ManagedAgentRestClient {
  final String? roomName;
  ManagedAgentRestClient._(this._api, this.name, this.projectId, this.roomName) {
    if (roomName != null && (roomName!.isEmpty || name == null)) throw ArgumentError('A room agent requires a project and room name');
    if ((name == null) != (projectId == null) || name == '' || projectId == '') {
      throw ArgumentError('Provide both a project ID and an agent name, or omit both');
    }
  }

  final Meshagent _api;
  final String? name;
  final String? projectId;

  (String, String) _named() {
    final agentName = name;
    final project = projectId;
    if (agentName == null || project == null) throw StateError('This operation requires a named agent on the MeshAgent API');
    return (project, agentName);
  }

  ArtifactsClient get artifacts => _artifacts(null);
  ManagedAgentThreadClient thread(String id) => ManagedAgentThreadClient._(_artifacts(artifactThreadId(id)));

  /// Chat clients can also select temporary threads that have no artifact area.
  ArtifactsClient? artifactsForThread(String? path) {
    if (path == null || projectId == null) return null;
    try {
      return thread(path).artifacts;
    } on ArgumentError {
      return null;
    }
  }

  ArtifactsClient _artifacts(String? threadId) {
    final (project, agentName) = _named();
    return ArtifactsClient._(_api, project, agentName, roomName, threadId);
  }

  late final TargetFilesClient files = projectId == null
      ? _api._siteFiles(FilesTargetKind.agent)
      : _api._files.forAgent(projectId: projectId!, agentName: name!, roomName: roomName);

  Future<ManagedAgent> get() {
    final (project, agentName) = _named();
    return _api.getAgent(projectId: project, roomName: roomName, name: agentName);
  }

  Future<void> update({required Map<String, dynamic> configuration}) async {
    final (project, _) = _named();
    await _api.updateAgent(projectId: project, roomName: roomName, agentId: (await get()).id, configuration: configuration);
  }

  Future<void> delete() async {
    final (project, _) = _named();
    await _api.deleteAgent(projectId: project, roomName: roomName, agentId: (await get()).id);
  }

  Future<AgentConnectionInfo> connect({String? email}) {
    final (project, agentName) = _named();
    return _api.connectAgent(projectId: project, roomName: roomName, agentName: agentName, email: email);
  }

  Future<List<Route>> listRoutes({int count = 100, int offset = 0, String? filter}) {
    final (project, resourceName) = _named();
    return _api.listAgentRoutes(
      projectId: project,
      roomName: roomName,
      agentName: resourceName,
      count: count,
      offset: offset,
      filter: filter,
    );
  }

  Future<RoutesPage> listRoutesPage({int count = 100, int offset = 0, String? filter}) {
    final (project, resourceName) = _named();
    return _api.listAgentRoutesPage(
      projectId: project,
      roomName: roomName,
      agentName: resourceName,
      count: count,
      offset: offset,
      filter: filter,
    );
  }

  Future<List<RoomSession>> listSessions({int limit = 25}) {
    final (project, agentName) = _named();
    return _api.listRecentSingleAgentSessions(project, agentName, roomName: roomName, limit: limit);
  }
}
