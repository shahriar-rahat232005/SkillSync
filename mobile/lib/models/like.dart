class LikeStatus {
  final bool isLiked;
  final int totalLikes;

  const LikeStatus({
    required this.isLiked,
    required this.totalLikes,
  });

  factory LikeStatus.fromJson(Map<String, dynamic> json) {
    return LikeStatus(
      isLiked: json['isLiked'] as bool,
      totalLikes: json['totalLikes'] as int,
    );
  }
}