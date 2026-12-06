import 'message.dart';

enum AppNotificationType {
  newMessage,
  joinRequest,
  joinRequestAccepted,
  joinRequestRejected,
  projectLike,
  projectComment,
  projectStatusChanged,
  newRating,
  unknown;

  static AppNotificationType fromValue(String value) {
    switch (value) {
      case 'NEW_MESSAGE':
        return AppNotificationType.newMessage;
      case 'JOIN_REQUEST':
        return AppNotificationType.joinRequest;
      case 'JOIN_REQUEST_ACCEPTED':
        return AppNotificationType.joinRequestAccepted;
      case 'JOIN_REQUEST_REJECTED':
        return AppNotificationType.joinRequestRejected;
      case 'PROJECT_LIKE':
        return AppNotificationType.projectLike;
      case 'PROJECT_COMMENT':
        return AppNotificationType.projectComment;
      case 'PROJECT_STATUS_CHANGED':
        return AppNotificationType.projectStatusChanged;
      case 'NEW_RATING':
        return AppNotificationType.newRating;
      default:
        return AppNotificationType.unknown;
    }
  }
}

class NotificationProject {
  final String id;
  final String title;
  final String status;

  const NotificationProject({
    required this.id,
    required this.title,
    required this.status,
  });

  factory NotificationProject.fromJson(Map<String, dynamic> json) {
    return NotificationProject(
      id: json['id'] as String,
      title: json['title'] as String,
      status: json['status'] as String,
    );
  }
}

class AppNotification {
  final String id;
  final AppNotificationType type;
  final String title;
  final String content;
  final String recipientId;
  final String? actorId;
  final String? projectId;
  final String? conversationId;
  final ChatUser? actor;
  final NotificationProject? project;
  final DateTime createdAt;
  final DateTime? readAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.content,
    required this.recipientId,
    this.actorId,
    this.projectId,
    this.conversationId,
    this.actor,
    this.project,
    required this.createdAt,
    this.readAt,
  });

  bool get isRead => readAt != null;

  bool get isUnread => readAt == null;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      type: AppNotificationType.fromValue(json['type'] as String),
      title: json['title'] as String,
      content: json['content'] as String,
      recipientId: json['recipientId'] as String,
      actorId: json['actorId'] as String?,
      projectId: json['projectId'] as String?,
      conversationId: json['conversationId'] as String?,
      actor: json['actor'] == null
          ? null
          : ChatUser.fromJson(Map<String, dynamic>.from(json['actor'] as Map)),
      project: json['project'] == null
          ? null
          : NotificationProject.fromJson(
              Map<String, dynamic>.from(json['project'] as Map),
            ),
      createdAt: DateTime.parse(json['createdAt'] as String),
      readAt: json['readAt'] == null
          ? null
          : DateTime.parse(json['readAt'] as String),
    );
  }

  AppNotification copyWith({DateTime? readAt}) {
    return AppNotification(
      id: id,
      type: type,
      title: title,
      content: content,
      recipientId: recipientId,
      actorId: actorId,
      projectId: projectId,
      conversationId: conversationId,
      actor: actor,
      project: project,
      createdAt: createdAt,
      readAt: readAt ?? this.readAt,
    );
  }
}

class NotificationListResult {
  final List<AppNotification> notifications;
  final int unreadCount;
  final ChatPagination pagination;

  const NotificationListResult({
    required this.notifications,
    required this.unreadCount,
    required this.pagination,
  });

  factory NotificationListResult.fromJson(Map<String, dynamic> json) {
    return NotificationListResult(
      notifications: (json['notifications'] as List<dynamic>)
          .map(
            (item) => AppNotification.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      unreadCount: (json['unreadCount'] as num).toInt(),
      pagination: ChatPagination.fromJson(
        Map<String, dynamic>.from(json['pagination'] as Map),
        totalKey: 'totalNotifications',
      ),
    );
  }
}

class NotificationReadResult {
  final int updatedCount;
  final DateTime readAt;

  const NotificationReadResult({
    required this.updatedCount,
    required this.readAt,
  });

  factory NotificationReadResult.fromJson(Map<String, dynamic> json) {
    return NotificationReadResult(
      updatedCount: (json['updatedCount'] as num).toInt(),
      readAt: DateTime.parse(json['readAt'] as String),
    );
  }
}
