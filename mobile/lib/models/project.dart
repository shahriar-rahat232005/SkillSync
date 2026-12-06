class Project {
  final String id;
  final String title;
  final String description;
  final String category;
  final String status;
  final String? location;
  final int teamSize;
  final DateTime? deadline;
  final String ownerId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final ProjectOwner? owner;
  final List<ProjectSkill> requiredSkills;
  final int joinRequestCount;

  // Cloudinary project cover image.
  final String? coverImageUrl;

  // OpenStreetMap project location.
  final double? latitude;
  final double? longitude;

  // Embedded YouTube video.
  final String? youtubeVideoId;

  const Project({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.status,
    this.location,
    required this.teamSize,
    this.deadline,
    required this.ownerId,
    required this.createdAt,
    required this.updatedAt,
    this.owner,
    this.requiredSkills = const [],
    this.joinRequestCount = 0,
    this.coverImageUrl,
    this.latitude,
    this.longitude,
    this.youtubeVideoId,
  });

  bool get hasCoverImage =>
      coverImageUrl != null && coverImageUrl!.trim().isNotEmpty;

  bool get hasLocation => location != null && location!.trim().isNotEmpty;

  bool get hasCoordinates {
    final lat = latitude;
    final lng = longitude;

    return lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
  }

  bool get hasYoutubeVideo =>
      youtubeVideoId != null &&
      RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(youtubeVideoId!);

  factory Project.fromJson(Map<String, dynamic> json) {
    final ownerJson = json['owner'];
    final skillsJson = json['requiredSkills'];
    final countJson = json['_count'];

    return Project(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String,
      category: json['category'] as String,
      status: json['status'] as String,
      location: json['location'] as String?,
      teamSize: json['teamSize'] as int,
      deadline: json['deadline'] != null
          ? DateTime.parse(json['deadline'] as String)
          : null,
      ownerId: json['ownerId'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      owner: ownerJson != null
          ? ProjectOwner.fromJson(ownerJson as Map<String, dynamic>)
          : null,
      requiredSkills: skillsJson is List
          ? skillsJson
                .map(
                  (skill) =>
                      ProjectSkill.fromJson(skill as Map<String, dynamic>),
                )
                .toList()
          : [],
      joinRequestCount: countJson is Map
          ? (countJson['joinRequests'] as int? ?? 0)
          : 0,
      coverImageUrl: json['coverImageUrl'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      youtubeVideoId: json['youtubeVideoId'] as String?,
    );
  }
}

class ProjectOwner {
  final String id;
  final String fullName;
  final String username;

  // Cloudinary profile picture.
  final String? profileImageUrl;

  const ProjectOwner({
    required this.id,
    required this.fullName,
    required this.username,
    this.profileImageUrl,
  });

  bool get hasProfileImage =>
      profileImageUrl != null && profileImageUrl!.trim().isNotEmpty;

  factory ProjectOwner.fromJson(Map<String, dynamic> json) {
    return ProjectOwner(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      username: json['username'] as String,
      profileImageUrl: json['profileImageUrl'] as String?,
    );
  }
}

class ProjectSkill {
  final String id;
  final String skillName;

  const ProjectSkill({required this.id, required this.skillName});

  factory ProjectSkill.fromJson(Map<String, dynamic> json) {
    return ProjectSkill(
      id: json['id'] as String,
      skillName: json['skillName'] as String,
    );
  }
}
