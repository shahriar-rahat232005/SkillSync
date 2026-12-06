class ChatUser {
  final String id;
  final String fullName;
  final String username;

  const ChatUser({
    required this.id,
    required this.fullName,
    required this.username,
  });

  factory ChatUser.fromJson(Map<String, dynamic> json) {
    return ChatUser(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      username: json['username'] as String,
    );
  }
}

class ChatMessage {
  final String id;
  final String conversationId;
  final String senderId;
  final String content;
  final ChatUser sender;
  final DateTime createdAt;
  final DateTime? readAt;

  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.sender,
    required this.createdAt,
    this.readAt,
  });

  bool get isRead => readAt != null;

  bool isSentBy(String userId) => senderId == userId;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String,
      conversationId: json['conversationId'] as String,
      senderId: json['senderId'] as String,
      content: json['content'] as String,
      sender: ChatUser.fromJson(
        Map<String, dynamic>.from(json['sender'] as Map),
      ),
      createdAt: DateTime.parse(json['createdAt'] as String),
      readAt: json['readAt'] == null
          ? null
          : DateTime.parse(json['readAt'] as String),
    );
  }

  ChatMessage copyWith({DateTime? readAt}) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      content: content,
      sender: sender,
      createdAt: createdAt,
      readAt: readAt ?? this.readAt,
    );
  }
}

class ChatPagination {
  final int currentPage;
  final int pageSize;
  final int totalItems;
  final int totalPages;

  const ChatPagination({
    required this.currentPage,
    required this.pageSize,
    required this.totalItems,
    required this.totalPages,
  });

  bool get hasNextPage => currentPage < totalPages;

  factory ChatPagination.fromJson(
    Map<String, dynamic> json, {
    required String totalKey,
  }) {
    return ChatPagination(
      currentPage: (json['currentPage'] as num).toInt(),
      pageSize: (json['pageSize'] as num).toInt(),
      totalItems: (json[totalKey] as num).toInt(),
      totalPages: (json['totalPages'] as num).toInt(),
    );
  }
}

class ChatUserSearchResult {
  final List<ChatUser> users;
  final ChatPagination pagination;

  const ChatUserSearchResult({required this.users, required this.pagination});

  factory ChatUserSearchResult.fromJson(Map<String, dynamic> json) {
    return ChatUserSearchResult(
      users: (json['users'] as List<dynamic>)
          .map(
            (item) => ChatUser.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList(),
      pagination: ChatPagination.fromJson(
        Map<String, dynamic>.from(json['pagination'] as Map),
        totalKey: 'totalUsers',
      ),
    );
  }
}

class MessageReadResult {
  final DateTime readAt;
  final int updatedCount;
  final int remainingUnread;

  const MessageReadResult({
    required this.readAt,
    required this.updatedCount,
    required this.remainingUnread,
  });

  factory MessageReadResult.fromJson(Map<String, dynamic> json) {
    return MessageReadResult(
      readAt: DateTime.parse(json['readAt'] as String),
      updatedCount: (json['updatedCount'] as num).toInt(),
      remainingUnread: (json['remainingUnread'] as num).toInt(),
    );
  }
}
