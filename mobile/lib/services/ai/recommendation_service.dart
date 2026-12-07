import 'package:flutter/foundation.dart';

import '../../models/project.dart';
import '../../models/project_recommendation.dart';
import '../../models/recommendation_features.dart';

import 'recommendation_inference_stub.dart'
    if (dart.library.io) 'recommendation_inference_native.dart';

class RecommendationService {
  final RecommendationInference _inference = RecommendationInference();

  bool _disposed = false;

  Future<List<ProjectRecommendation>> recommendProjects({
    required String currentUserId,
    required Iterable<String> userSkills,
    required List<Project> projects,
    Map<String, double> categoryPreferences = const {},
    Map<String, int> acceptedCollaboratorCounts = const {},
    Set<String> excludedProjectIds = const {},
    int limit = 20,
    DateTime? now,
  }) async {
    if (_disposed) {
      throw StateError('Recommendation service has been disposed.');
    }

    if (limit <= 0) {
      return [];
    }

    final currentTime = now ?? DateTime.now();

    final normalizedUserSkills = RecommendationFeatures.normalizeSkills(
      userSkills,
    );

    final normalizedPreferences = <String, double>{
      for (final entry in categoryPreferences.entries)
        entry.key.trim().toUpperCase(): entry.value,
    };

    final candidates = <Project>[];

    final seenProjectIds = <String>{};

    for (final project in projects) {
      if (project.ownerId == currentUserId) {
        continue;
      }

      if (project.status.toUpperCase() != 'OPEN') {
        continue;
      }

      if (excludedProjectIds.contains(project.id)) {
        continue;
      }

      if (project.deadline != null && !project.deadline!.isAfter(currentTime)) {
        continue;
      }

      if (project.teamSize <= 1) {
        continue;
      }

      final acceptedCount = acceptedCollaboratorCounts[project.id];

      if (acceptedCount != null && acceptedCount >= project.teamSize - 1) {
        continue;
      }

      if (!seenProjectIds.add(project.id)) {
        continue;
      }

      candidates.add(project);
    }

    if (candidates.isEmpty) {
      return [];
    }

    final nativeAvailable = await _inference.initialize();

    if (_disposed) {
      throw StateError('Recommendation service has been disposed.');
    }

    if (nativeAvailable) {
      try {
        return _rankProjects(
          projects: candidates,
          userSkills: normalizedUserSkills,
          categoryPreferences: normalizedPreferences,
          acceptedCollaboratorCounts: acceptedCollaboratorCounts,
          engine: RecommendationEngine.tensorFlowLite,
          limit: limit,
          now: currentTime,
        );
      } catch (error) {
        debugPrint('TensorFlow Lite inference failed: $error');
      }
    }

    // If native inference is unavailable, use the
    // original weighted compatibility function.
    //
    // Recalculate the entire list so that all projects
    // in one ranking use the same scoring engine.
    return _rankProjects(
      projects: candidates,
      userSkills: normalizedUserSkills,
      categoryPreferences: normalizedPreferences,
      acceptedCollaboratorCounts: acceptedCollaboratorCounts,
      engine: RecommendationEngine.weightedFallback,
      limit: limit,
      now: currentTime,
    );
  }

  List<ProjectRecommendation> _rankProjects({
    required List<Project> projects,
    required Set<String> userSkills,
    required Map<String, double> categoryPreferences,
    required Map<String, int> acceptedCollaboratorCounts,
    required RecommendationEngine engine,
    required int limit,
    required DateTime now,
  }) {
    final recommendations = <ProjectRecommendation>[];

    for (final project in projects) {
      final features = RecommendationFeatures.fromProject(
        project: project,
        userSkills: userSkills,
        categoryPreferences: categoryPreferences,
        acceptedCollaboratorCount: acceptedCollaboratorCounts[project.id],
        now: now,
      );

      final score = engine == RecommendationEngine.tensorFlowLite
          ? _inference.predict(features.toInput())
          : features.calculateFallbackScore();

      final matchedSkills = <String>[];
      final missingSkills = <String>[];

      final seenSkills = <String>{};

      for (final skill in project.requiredSkills) {
        final normalized = skill.skillName.trim().toLowerCase();

        if (normalized.isEmpty || !seenSkills.add(normalized)) {
          continue;
        }

        if (userSkills.contains(normalized)) {
          matchedSkills.add(skill.skillName.trim());
        } else {
          missingSkills.add(skill.skillName.trim());
        }
      }

      recommendations.add(
        ProjectRecommendation(
          project: project,
          score: score,
          features: features,
          matchedSkills: List.unmodifiable(matchedSkills),
          missingSkills: List.unmodifiable(missingSkills),
          engine: engine,
        ),
      );
    }

    recommendations.sort((first, second) {
      final scoreComparison = second.score.compareTo(first.score);

      if (scoreComparison != 0) {
        return scoreComparison;
      }

      final dateComparison = second.project.createdAt.compareTo(
        first.project.createdAt,
      );

      if (dateComparison != 0) {
        return dateComparison;
      }

      return first.project.id.compareTo(second.project.id);
    });

    return recommendations.take(limit).toList(growable: false);
  }

  // Derive category preferences from projects that
  // the user has saved, liked or collaborated on.
  static Map<String, double> buildCategoryPreferences({
    Iterable<Project> bookmarkedProjects = const [],
    Iterable<Project> likedProjects = const [],
    Iterable<Project> collaboratedProjects = const [],
  }) {
    final categoryScores = <String, double>{};

    void addProjects(Iterable<Project> projects, double weight) {
      final seenIds = <String>{};

      for (final project in projects) {
        if (!seenIds.add(project.id)) {
          continue;
        }

        final category = project.category.trim().toUpperCase();

        if (category.isEmpty) {
          continue;
        }

        categoryScores.update(
          category,
          (value) => value + weight,
          ifAbsent: () => weight,
        );
      }
    }

    addProjects(bookmarkedProjects, 2.0);
    addProjects(likedProjects, 1.0);
    addProjects(collaboratedProjects, 3.0);

    if (categoryScores.isEmpty) {
      return {};
    }

    final maximumScore = categoryScores.values.reduce(
      (first, second) => first > second ? first : second,
    );

    return {
      for (final entry in categoryScores.entries)
        entry.key: entry.value / maximumScore,
    };
  }

  void dispose() {
    if (_disposed) {
      return;
    }

    _disposed = true;

    _inference.dispose();
  }
}
