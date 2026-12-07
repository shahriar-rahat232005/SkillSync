import 'message.dart';

class Conversation {
  final String id;
  final String firstUserId;
  final String secondUserId;
  final ChatUser firstUser;
  final ChatUser secondUser;
  final ChatMessage? lastMessage;
  final int unreadCount;
  final DateTime? lastMessageAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  final bool isBlocked;
  final bool blockedByMe;

  const Conversation({
    required this.id,
    required this.firstUserId,
    required this.secondUserId,
    required this.firstUser,
    required this.secondUser,
    this.lastMessage,
    this.unreadCount = 0,
    this.lastMessageAt,
    required this.createdAt,
    required this.updatedAt,
    this.isBlocked = false,
    this.blockedByMe = false,
  });

  bool get hasUnreadMessages => unreadCount > 0;

  bool get canSendMessages => !isBlocked && !blockedByMe;

  ChatUser otherUser(String currentUserId) {
    if (currentUserId == firstUserId) {
      return secondUser;
    }

    if (currentUserId == secondUserId) {
      return firstUser;
    }

    throw StateError('The current user is not a conversation participant.');
  }

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final blockedByMe = json['blockedByMe'] == true;

    return Conversation(
      id: json['id'] as String,
      firstUserId: json['firstUserId'] as String,
      secondUserId: json['secondUserId'] as String,
      firstUser: ChatUser.fromJson(
        Map<String, dynamic>.from(json['firstUser'] as Map),
      ),
      secondUser: ChatUser.fromJson(
        Map<String, dynamic>.from(json['secondUser'] as Map),
      ),
      lastMessage: json['lastMessage'] == null
          ? null
          : ChatMessage.fromJson(
              Map<String, dynamic>.from(json['lastMessage'] as Map),
            ),
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      lastMessageAt: json['lastMessageAt'] == null
          ? null
          : DateTime.parse(json['lastMessageAt'] as String),
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      isBlocked: json['isBlocked'] == true || blockedByMe,
      blockedByMe: blockedByMe,
    );
  }
}

class ConversationListResult {
  final List<Conversation> conversations;
  final ChatPagination pagination;

  const ConversationListResult({
    required this.conversations,
    required this.pagination,
  });

  factory ConversationListResult.fromJson(Map<String, dynamic> json) {
    return ConversationListResult(
      conversations: (json['conversations'] as List<dynamic>)
          .map(
            (item) =>
                Conversation.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      pagination: ChatPagination.fromJson(
        Map<String, dynamic>.from(json['pagination'] as Map),
        totalKey: 'totalConversations',
      ),
    );
  }
}

class MessageListResult {
  final Conversation conversation;
  final List<ChatMessage> messages;
  final ChatPagination pagination;

  const MessageListResult({
    required this.conversation,
    required this.messages,
    required this.pagination,
  });

  factory MessageListResult.fromJson(Map<String, dynamic> json) {
    return MessageListResult(
      conversation: Conversation.fromJson(
        Map<String, dynamic>.from(json['conversation'] as Map),
      ),
      messages: (json['messages'] as List<dynamic>)
          .map(
            (item) =>
                ChatMessage.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      pagination: ChatPagination.fromJson(
        Map<String, dynamic>.from(json['pagination'] as Map),
        totalKey: 'totalMessages',
      ),
    );
  }
}
