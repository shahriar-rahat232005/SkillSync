import 'dart:math' as math;

import 'project.dart';

class RecommendationFeatures {
  final double skillCoverage;
  final double skillSimilarity;
  final double categoryPreference;
  final double teamCapacity;
  final double deadlineSuitability;

  const RecommendationFeatures({
    required this.skillCoverage,
    required this.skillSimilarity,
    required this.categoryPreference,
    required this.teamCapacity,
    required this.deadlineSuitability,
  });

  static Set<String> normalizeSkills(Iterable<String> skills) {
    return skills
        .map((skill) => skill.trim().toLowerCase())
        .where((skill) => skill.isNotEmpty)
        .toSet();
  }

  factory RecommendationFeatures.fromProject({
    required Project project,
    required Iterable<String> userSkills,
    Map<String, double> categoryPreferences = const {},
    int? acceptedCollaboratorCount,
    DateTime? now,
  }) {
    final normalizedUserSkills = normalizeSkills(userSkills);

    final requiredSkills = normalizeSkills(
      project.requiredSkills.map((skill) => skill.skillName),
    );

    final matchedSkills = normalizedUserSkills.intersection(requiredSkills);

    final allSkills = normalizedUserSkills.union(requiredSkills);

    final skillCoverage = requiredSkills.isEmpty
        ? 0.0
        : matchedSkills.length / requiredSkills.length;

    final skillSimilarity = allSkills.isEmpty
        ? 0.0
        : matchedSkills.length / allSkills.length;

    final categoryPreference = _normalize(
      categoryPreferences[project.category.toUpperCase()] ?? 0.5,
    );

    double teamCapacity = 0.5;

    // The project owner occupies one team position.
    // Pending join requests do not occupy team positions.
    if (acceptedCollaboratorCount != null) {
      final totalCapacity = math.max(0, project.teamSize - 1);

      final occupied = math.max(0, acceptedCollaboratorCount);

      final available = math.max(0, totalCapacity - occupied);

      teamCapacity = totalCapacity == 0 ? 0.0 : available / totalCapacity;
    }

    final currentTime = now ?? DateTime.now();

    double deadlineSuitability = 1.0;

    final deadline = project.deadline;

    if (deadline != null) {
      final remainingHours = deadline.difference(currentTime).inMinutes / 60.0;

      // A deadline at least 30 days away receives
      // the maximum deadline suitability score.
      deadlineSuitability = _normalize(remainingHours / (30 * 24));
    }

    return RecommendationFeatures(
      skillCoverage: _normalize(skillCoverage),
      skillSimilarity: _normalize(skillSimilarity),
      categoryPreference: categoryPreference,
      teamCapacity: _normalize(teamCapacity),
      deadlineSuitability: deadlineSuitability,
    );
  }

  static double _normalize(double value) {
    if (!value.isFinite) {
      return 0.0;
    }

    return value.clamp(0.0, 1.0).toDouble();
  }

  List<double> toInput() {
    return [
      _normalize(skillCoverage),
      _normalize(skillSimilarity),
      _normalize(categoryPreference),
      _normalize(teamCapacity),
      _normalize(deadlineSuitability),
    ];
  }

  // Used on platforms where native TensorFlow Lite
  // inference is unavailable, such as Chrome.
  double calculateFallbackScore() {
    const weights = [0.50, 0.20, 0.15, 0.10, 0.05];

    final features = toInput();

    double score = 0.0;

    for (int i = 0; i < weights.length; i++) {
      score += features[i] * weights[i];
    }

    return _normalize(score);
  }
}
