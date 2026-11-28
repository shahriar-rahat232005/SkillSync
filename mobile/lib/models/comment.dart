class Comment {
  final String id;
  final String content;
  final String userId;
  final String projectId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final CommentUser user;

  const Comment({
    required this.id,
    required this.content,
    required this.userId,
    required this.projectId,
    required this.createdAt,
    required this.updatedAt,
    required this.user,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: json['id'] as String,
      content: json['content'] as String,
      userId: json['userId'] as String,
      projectId: json['projectId'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      user: CommentUser.fromJson(
        json['user'] as Map<String, dynamic>,
      ),
    );
  }

  bool get isEdited => updatedAt.isAfter(createdAt);
}

class CommentUser {
  final String id;
  final String fullName;
  final String username;

  const CommentUser({
    required this.id,
    required this.fullName,
    required this.username,
  });

  factory CommentUser.fromJson(Map<String, dynamic> json) {
    return CommentUser(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      username: json['username'] as String,
    );
  }
}

class CommentPage {
  final List<Comment> comments;
  final int page;
  final int limit;
  final int totalComments;
  final int totalPages;

  const CommentPage({
    required this.comments,
    required this.page,
    required this.limit,
    required this.totalComments,
    required this.totalPages,
  });

  factory CommentPage.fromJson(Map<String, dynamic> json) {
    final pagination =
        json['pagination'] as Map<String, dynamic>;

    return CommentPage(
      comments: (json['comments'] as List)
          .map(
            (comment) => Comment.fromJson(
              comment as Map<String, dynamic>,
            ),
          )
          .toList(),
      page: pagination['page'] as int,
      limit: pagination['limit'] as int,
      totalComments: pagination['totalComments'] as int,
      totalPages: pagination['totalPages'] as int,
    );
  }

  bool get hasMore => page < totalPages;
}