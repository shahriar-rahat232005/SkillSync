enum AiAction {
  projectIdeas('PROJECT_IDEAS', 'Generate Project Ideas'),
  improveDescription('IMPROVE_DESCRIPTION', 'Improve Description'),
  suggestSkills('SUGGEST_SKILLS', 'Suggest Required Skills'),
  suggestRoles('SUGGEST_ROLES', 'Suggest Team Roles'),
  projectRoadmap('PROJECT_ROADMAP', 'Generate Project Roadmap');

  final String value;
  final String label;

  const AiAction(this.value, this.label);

  String get description {
    switch (this) {
      case AiAction.projectIdeas:
        return 'Discover collaborative project ideas based on your skills and interests.';

      case AiAction.improveDescription:
        return 'Improve your project description while preserving its original meaning.';

      case AiAction.suggestSkills:
        return 'Identify the technical and teamwork skills needed for your project.';

      case AiAction.suggestRoles:
        return 'Find suitable team roles and responsibilities for your project.';

      case AiAction.projectRoadmap:
        return 'Generate a structured development plan with tasks and milestones.';
    }
  }
}

class AiGenerationResult {
  final AiAction action;
  final String text;
  final String model;
  final DateTime generatedAt;
  final bool truncated;
  final int promptTokens;
  final int outputTokens;
  final int totalTokens;

  const AiGenerationResult({
    required this.action,
    required this.text,
    required this.model,
    required this.generatedAt,
    required this.truncated,
    required this.promptTokens,
    required this.outputTokens,
    required this.totalTokens,
  });

  factory AiGenerationResult.fromJson(Map<String, dynamic> json) {
    final usage = json['usage'];

    if (usage is! Map<String, dynamic>) {
      throw const FormatException('Invalid AI usage information.');
    }

    final text = json['text'];

    if (text is! String || text.trim().isEmpty) {
      throw const FormatException('AI response is empty.');
    }

    return AiGenerationResult(
      action: AiAction.values.firstWhere(
        (action) => action.value == json['action'],
      ),
      text: text,
      model: json['model'] as String,
      generatedAt: DateTime.parse(json['generatedAt'] as String),
      truncated: json['truncated'] as bool,
      promptTokens: usage['promptTokens'] as int,
      outputTokens: usage['outputTokens'] as int,
      totalTokens: usage['totalTokens'] as int,
    );
  }
}
