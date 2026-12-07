import 'project.dart';
import 'recommendation_features.dart';

enum RecommendationEngine { tensorFlowLite, weightedFallback }

class ProjectRecommendation {
  final Project project;
  final double score;
  final RecommendationFeatures features;
  final List<String> matchedSkills;
  final List<String> missingSkills;
  final RecommendationEngine engine;

  const ProjectRecommendation({
    required this.project,
    required this.score,
    required this.features,
    required this.matchedSkills,
    required this.missingSkills,
    required this.engine,
  });

  double get percentage => score.clamp(0.0, 1.0).toDouble() * 100;

  String get formattedPercentage => '${percentage.toStringAsFixed(1)}%';

  bool get usesTensorFlowLite => engine == RecommendationEngine.tensorFlowLite;

  String get engineLabel {
    switch (engine) {
      case RecommendationEngine.tensorFlowLite:
        return 'TensorFlow Lite';

      case RecommendationEngine.weightedFallback:
        return 'Compatibility scoring';
    }
  }

  String get compatibilityLabel {
    if (percentage >= 85) {
      return 'Excellent match';
    }

    if (percentage >= 70) {
      return 'Good match';
    }

    if (percentage >= 45) {
      return 'Moderate match';
    }

    if (percentage >= 20) {
      return 'Low match';
    }

    return 'Very low match';
  }
}
