
class JoinRequest {
  final String id;
  final String? message;
  final String status;
  final DateTime createdAt;
  final JoinRequestUser user;

  JoinRequest({
    required this.id,
    this.message,
    required this.status,
    required this.createdAt,
    required this.user,
  });

  factory JoinRequest.fromJson(Map<String, dynamic> json) {
    return JoinRequest(
      id: json['id'] as String,
      message: json['message'] as String?,
      status: json['status'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      user: JoinRequestUser.fromJson(
        json['user'] as Map<String, dynamic>,
      ),
    );
  }
}

class JoinRequestUser {
  final String id;
  final String fullName;
  final String username;
  final String? email;

  JoinRequestUser({
    required this.id,
    required this.fullName,
    required this.username,
    this.email,
  });

  factory JoinRequestUser.fromJson(Map<String, dynamic> json) {
    return JoinRequestUser(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      username: json['username'] as String,
      email: json['email'] as String?,
    );
  }
}
