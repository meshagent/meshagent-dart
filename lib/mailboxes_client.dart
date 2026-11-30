import 'package:meshagent/client.dart';

class MailAddress {
  const MailAddress({required this.email, this.name});

  final String email;
  final String? name;

  Map<String, dynamic> toJson() => {'email': email, 'name': ?name};
}

class MailPersonalization {
  const MailPersonalization({required this.to, this.cc = const [], this.bcc = const [], this.subject});

  final List<MailAddress> to;
  final List<MailAddress> cc;
  final List<MailAddress> bcc;
  final String? subject;

  Map<String, dynamic> toJson() => {
    'to': to.map((address) => address.toJson()).toList(),
    if (cc.isNotEmpty) 'cc': cc.map((address) => address.toJson()).toList(),
    if (bcc.isNotEmpty) 'bcc': bcc.map((address) => address.toJson()).toList(),
    'subject': ?subject,
  };
}

class MailContent {
  const MailContent.text(this.value) : type = 'text/plain';
  const MailContent.html(this.value) : type = 'text/html';

  final String type;
  final String value;

  Map<String, dynamic> toJson() => {'type': type, 'value': value};
}

enum MailAttachmentDisposition { attachment, inline }

class MailAttachment {
  const MailAttachment({required this.filename, required this.content, this.type, this.disposition, this.contentId});

  final String filename;
  final String content;
  final String? type;
  final MailAttachmentDisposition? disposition;
  final String? contentId;

  Map<String, dynamic> toJson() => {
    'filename': filename,
    'content': content,
    'type': ?type,
    'disposition': ?disposition?.name,
    'content_id': ?contentId,
  };
}

class MailSendRequest {
  const MailSendRequest({
    this.from,
    required this.personalizations,
    this.subject,
    required this.content,
    this.replyTo,
    this.attachments = const [],
    this.headers = const {},
  });

  final MailAddress? from;
  final List<MailPersonalization> personalizations;
  final String? subject;
  final List<MailContent> content;
  final MailAddress? replyTo;
  final List<MailAttachment> attachments;
  final Map<String, String> headers;

  Map<String, dynamic> toJson() => {
    'from': ?from?.toJson(),
    'personalizations': personalizations.map((value) => value.toJson()).toList(),
    'subject': ?subject,
    'content': content.map((value) => value.toJson()).toList(),
    'reply_to': ?replyTo?.toJson(),
    if (attachments.isNotEmpty) 'attachments': attachments.map((value) => value.toJson()).toList(),
    if (headers.isNotEmpty) 'headers': headers,
  };
}

class MailMessageSubmission {
  MailMessageSubmission.fromJson(Map<String, dynamic> json)
    : messageId = json['message_id'] as String,
      acceptedRecipients = json['accepted_recipients'] as int,
      rejectedRecipients = json['rejected_recipients'] as int? ?? 0;

  final String messageId;
  final int acceptedRecipients;
  final int rejectedRecipients;
}

class MailSubmission {
  MailSubmission.fromJson(Map<String, dynamic> json)
    : submissionId = json['submission_id'] as String,
      messages = (json['messages'] as List).cast<Map<String, dynamic>>().map(MailMessageSubmission.fromJson).toList();

  final String submissionId;
  final List<MailMessageSubmission> messages;
}

class MailboxesClient {
  MailboxesClient(this._api);

  final Meshagent _api;

  ProjectMailboxesClient forProject({required String projectId}) => ProjectMailboxesClient._(_api, projectId);
}

class ProjectMailboxesClient {
  ProjectMailboxesClient._(this._api, this._projectId);

  final Meshagent _api;
  final String _projectId;

  MailboxClient mailbox(String address) => _api.mailbox(address: address, projectId: _projectId);
}

class MailboxClient {
  MailboxClient(this._api, {required String projectId, required String address}) : _projectId = projectId, _address = address;

  final Meshagent _api;
  final String _projectId;
  final String _address;

  Future<MailSubmission> send(MailSendRequest request) => _api.sendFromMailbox(projectId: _projectId, address: _address, request: request);

  Future<MailboxDeliveriesPage> listDeliveries({int count = 100, int offset = 0, String? status, String? recipient, String? messageId}) =>
      _api.listMailboxDeliveries(
        projectId: _projectId,
        address: _address,
        count: count,
        offset: offset,
        status: status,
        recipient: recipient,
        messageId: messageId,
      );

  Future<MailboxDelivery> getDelivery(String deliveryId) =>
      _api.getMailboxDelivery(projectId: _projectId, address: _address, deliveryId: deliveryId);

  Future<MailboxDeliveryEventsPage> listDeliveryEvents(String deliveryId, {int count = 100, int offset = 0}) =>
      _api.listMailboxDeliveryEvents(projectId: _projectId, address: _address, deliveryId: deliveryId, count: count, offset: offset);
}
