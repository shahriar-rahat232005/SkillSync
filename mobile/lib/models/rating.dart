
class RatingUser {
  final String id;
  final String fullName;
  final String username;

  const RatingUser({
    required this.id,
    required this.fullName,
    required this.username,
  });

  factory RatingUser.fromJson(Map<String, dynamic> json) {
    return RatingUser(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      username: json['username'] as String,
    );
  }
}

class RatingProject {
  final String id;
  final String title;

  const RatingProject({
    required this.id,
    required this.title,
  });

  factory RatingProject.fromJson(
    Map<String, dynamic> json,
  ) {
    return RatingProject(
      id: json['id'] as String,
      title: json['title'] as String,
    );
  }
}

class Rating {
  final String id;
  final int score;
  final String? review;

  final String reviewerId;
  final String recipientId;
  final String projectId;

  final RatingUser reviewer;
  final RatingUser recipient;
  final RatingProject project;

  final DateTime createdAt;
  final DateTime updatedAt;

  const Rating({
    required this.id,
    required this.score,
    this.review,
    required this.reviewerId,
    required this.recipientId,
    required this.projectId,
    required this.reviewer,
    required this.recipient,
    required this.project,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Rating.fromJson(Map<String, dynamic> json) {
    return Rating(
      id: json['id'] as String,
      score: json['score'] as int,
      review: json['review'] as String?,
      reviewerId: json['reviewerId'] as String,
      recipientId: json['recipientId'] as String,
      projectId: json['projectId'] as String,
      reviewer: RatingUser.fromJson(
        json['reviewer'] as Map<String, dynamic>,
      ),
      recipient: RatingUser.fromJson(
        json['recipient'] as Map<String, dynamic>,
      ),
      project: RatingProject.fromJson(
        json['project'] as Map<String, dynamic>,
      ),
      createdAt: DateTime.parse(
        json['createdAt'] as String,
      ),
      updatedAt: DateTime.parse(
        json['updatedAt'] as String,
      ),
    );
  }
}

// A rating already submitted to a collaborator.
class ExistingRating {
  final String id;
  final String recipientId;
  final int score;
  final String? review;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ExistingRating({
    required this.id,
    required this.recipientId,
    required this.score,
    this.review,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ExistingRating.fromJson(
    Map<String, dynamic> json,
  ) {
    return ExistingRating(
      id: json['id'] as String,
      recipientId: json['recipientId'] as String,
      score: json['score'] as int,
      review: json['review'] as String?,
      createdAt: DateTime.parse(
        json['createdAt'] as String,
      ),
      updatedAt: DateTime.parse(
        json['updatedAt'] as String,
      ),
    );
  }
}

// A collaborator eligible to receive a rating.
class RatingCandidate {
  final String id;
  final String fullName;
  final String username;
  final bool isOwner;
  final ExistingRating? existingRating;

  const RatingCandidate({
    required this.id,
    required this.fullName,
    required this.username,
    required this.isOwner,
    this.existingRating,
  });

  bool get hasRated => existingRating != null;

  factory RatingCandidate.fromJson(
    Map<String, dynamic> json,
  ) {
    final existingRatingJson = json['existingRating'];

    return RatingCandidate(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      username: json['username'] as String,
      isOwner: json['isOwner'] == true,
      existingRating: existingRatingJson == null
          ? null
          : ExistingRating.fromJson(
              existingRatingJson as Map<String, dynamic>,
            ),
    );
  }
}

// Eligible collaborators for a completed project.
class RatingCandidatesResult {
  final RatingProject project;
  final String status;
  final List<RatingCandidate> candidates;

  const RatingCandidatesResult({
    required this.project,
    required this.status,
    required this.candidates,
  });

  factory RatingCandidatesResult.fromJson(
    Map<String, dynamic> json,
  ) {
    final projectJson =
        json['project'] as Map<String, dynamic>;

    return RatingCandidatesResult(
      project: RatingProject.fromJson(projectJson),
      status: projectJson['status'] as String,
      candidates: (json['candidates'] as List<dynamic>)
          .map(
            (item) => RatingCandidate.fromJson(
              item as Map<String, dynamic>,
            ),
          )
          .toList(growable: false),
    );
  }
}

// Average rating and total number of received ratings.
class RatingSummary {
  final double? averageRating;
  final int totalRatings;

  const RatingSummary({
    required this.averageRating,
    required this.totalRatings,
  });

  bool get hasRatings => totalRatings > 0;

  factory RatingSummary.fromJson(
    Map<String, dynamic> json,
  ) {
    return RatingSummary(
      averageRating:
          (json['averageRating'] as num?)?.toDouble(),
      totalRatings: json['totalRatings'] as int,
    );
  }
}

// Pagination information.
class RatingPagination {
  final int currentPage;
  final int pageSize;
  final int totalRatings;
  final int totalPages;

  const RatingPagination({
    required this.currentPage,
    required this.pageSize,
    required this.totalRatings,
    required this.totalPages,
  });

  bool get hasNextPage => currentPage < totalPages;

  factory RatingPagination.fromJson(
    Map<String, dynamic> json,
  ) {
    return RatingPagination(
      currentPage: json['currentPage'] as int,
      pageSize: json['pageSize'] as int,
      totalRatings: json['totalRatings'] as int,
      totalPages: json['totalPages'] as int,
    );
  }
}

// Complete received-ratings response.
class UserRatingsResult {
  final RatingUser user;
  final List<Rating> ratings;
  final RatingSummary summary;
  final RatingPagination pagination;

  const UserRatingsResult({
    required this.user,
    required this.ratings,
    required this.summary,
    required this.pagination,
  });

  factory UserRatingsResult.fromJson(
    Map<String, dynamic> json,
  ) {
    return UserRatingsResult(
      user: RatingUser.fromJson(
        json['user'] as Map<String, dynamic>,
      ),
      ratings: (json['ratings'] as List<dynamic>)
          .map(
            (item) => Rating.fromJson(
              item as Map<String, dynamic>,
            ),
          )
          .toList(growable: false),
      summary: RatingSummary.fromJson(
        json['summary'] as Map<String, dynamic>,
      ),
      pagination: RatingPagination.fromJson(
        json['pagination'] as Map<String, dynamic>,
      ),
    );
  }
}
