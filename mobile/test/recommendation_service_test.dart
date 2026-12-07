import 'package:flutter_test/flutter_test.dart';

import 'package:skillsync/models/project.dart';
import 'package:skillsync/models/project_recommendation.dart';
import 'package:skillsync/models/recommendation_features.dart';
import 'package:skillsync/services/ai/recommendation_service.dart';

final testTime = DateTime.utc(2026, 12, 7);

Project createProject({
  required String id,
  String ownerId = 'another-user',
  String status = 'OPEN',
  String category = 'PROGRAMMING',
  List<String> skills = const ['Flutter', 'Dart'],
  int teamSize = 4,
  DateTime? deadline,
}) {
  return Project(
    id: id,
    title: 'Test project $id',
    description: 'Recommendation test project',
    category: category,
    status: status,
    teamSize: teamSize,
    deadline: deadline,
    ownerId: ownerId,
    createdAt: testTime,
    updatedAt: testTime,
    requiredSkills: [
      for (int i = 0; i < skills.length; i++)
        ProjectSkill(id: '$id-skill-$i', skillName: skills[i]),
    ],
  );
}

void main() {
  group('Recommendation features', () {
    test('Normalizes skills and removes duplicates', () {
      final result = RecommendationFeatures.normalizeSkills([
        'Flutter',
        ' flutter ',
        'DART',
        '',
        'Dart',
      ]);

      expect(result, {'flutter', 'dart'});
    });

    test('Calculates skill coverage and similarity', () {
      final project = createProject(
        id: 'p1',
        skills: ['Flutter', 'Dart', 'MySQL'],
      );

      final features = RecommendationFeatures.fromProject(
        project: project,
        userSkills: ['flutter', 'dart', 'Python'],
        now: testTime,
      );

      expect(features.skillCoverage, closeTo(2 / 3, 0.0001));

      expect(features.skillSimilarity, closeTo(0.5, 0.0001));
    });

    test('Calculates available team capacity', () {
      final project = createProject(id: 'p2', teamSize: 5);

      final features = RecommendationFeatures.fromProject(
        project: project,
        userSkills: ['Flutter'],
        acceptedCollaboratorCount: 2,
        now: testTime,
      );

      expect(features.teamCapacity, 0.5);
    });

    test('Uses neutral capacity when count is unknown', () {
      final features = RecommendationFeatures.fromProject(
        project: createProject(id: 'p3'),
        userSkills: ['Flutter'],
        now: testTime,
      );

      expect(features.teamCapacity, 0.5);
    });

    test('Calculates deadline suitability', () {
      final project = createProject(
        id: 'p4',
        deadline: testTime.add(const Duration(days: 15)),
      );

      final features = RecommendationFeatures.fromProject(
        project: project,
        userSkills: ['Flutter'],
        now: testTime,
      );

      expect(features.deadlineSuitability, closeTo(0.5, 0.0001));
    });

    test('Fallback score follows model target weights', () {
      const features = RecommendationFeatures(
        skillCoverage: 0.8,
        skillSimilarity: 0.7,
        categoryPreference: 0.8,
        teamCapacity: 0.7,
        deadlineSuitability: 0.8,
      );

      expect(features.calculateFallbackScore(), closeTo(0.77, 0.0001));
    });

    test('Feature values remain within valid range', () {
      const features = RecommendationFeatures(
        skillCoverage: 2.0,
        skillSimilarity: -1.0,
        categoryPreference: 0.5,
        teamCapacity: 0.8,
        deadlineSuitability: 1.0,
      );

      expect(features.toInput(), [1.0, 0.0, 0.5, 0.8, 1.0]);
    });
  });

  group('Recommendation service', () {
    late RecommendationService service;

    setUp(() {
      service = RecommendationService();
    });

    tearDown(() {
      service.dispose();
    });

    test('Ranks projects by compatibility', () async {
      final results = await service.recommendProjects(
        currentUserId: 'current-user',
        userSkills: ['Flutter', 'Dart'],
        projects: [
          createProject(id: 'low-match', skills: ['Java', 'Spring']),
          createProject(id: 'high-match', skills: ['Flutter', 'Dart']),
        ],
        now: testTime,
      );

      expect(results.length, 2);

      expect(results.first.project.id, 'high-match');

      expect(results.first.score, greaterThan(results.last.score));

      expect(results.first.engine, RecommendationEngine.weightedFallback);
    });

    test('Excludes owned and unavailable projects', () async {
      final results = await service.recommendProjects(
        currentUserId: 'current-user',
        userSkills: ['Flutter'],
        projects: [
          createProject(id: 'owned', ownerId: 'current-user'),
          createProject(id: 'completed', status: 'COMPLETED'),
          createProject(
            id: 'expired',
            deadline: testTime.subtract(const Duration(days: 1)),
          ),
          createProject(id: 'full'),
          createProject(id: 'excluded'),
          createProject(id: 'available'),
        ],
        acceptedCollaboratorCounts: {'full': 3},
        excludedProjectIds: {'excluded'},
        now: testTime,
      );

      expect(results.length, 1);

      expect(results.first.project.id, 'available');
    });

    test('Removes duplicate projects and applies limit', () async {
      final results = await service.recommendProjects(
        currentUserId: 'current-user',
        userSkills: ['Flutter'],
        projects: [
          createProject(id: 'p1'),
          createProject(id: 'p1'),
          createProject(id: 'p2'),
        ],
        limit: 1,
        now: testTime,
      );

      expect(results.length, 1);
    });

    test('Identifies matched and missing skills', () async {
      final results = await service.recommendProjects(
        currentUserId: 'current-user',
        userSkills: ['flutter'],
        projects: [
          createProject(id: 'p1', skills: ['Flutter', 'Dart', 'MySQL']),
        ],
        now: testTime,
      );

      expect(results.first.matchedSkills, ['Flutter']);

      expect(results.first.missingSkills, ['Dart', 'MySQL']);
    });

    test('Builds category preferences from activity', () {
      final preferences = RecommendationService.buildCategoryPreferences(
        bookmarkedProjects: [createProject(id: 'p1', category: 'PROGRAMMING')],
        likedProjects: [createProject(id: 'p2', category: 'RESEARCH')],
        collaboratedProjects: [
          createProject(id: 'p3', category: 'PROGRAMMING'),
        ],
      );

      expect(preferences['PROGRAMMING'], 1.0);

      expect(preferences['RESEARCH'], closeTo(0.2, 0.0001));
    });
  });
}
