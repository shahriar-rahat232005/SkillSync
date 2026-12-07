import 'package:flutter/material.dart';

import '../../models/project_recommendation.dart';
import '../../services/ai/recommendation_data_service.dart';
import '../../services/ai/recommendation_service.dart';
import '../../services/api_service.dart';
import '../../services/session_recovery_service.dart';

class RecommendedProjectsScreen extends StatefulWidget {
  final void Function(BuildContext context, String projectId) onOpenProject;

  const RecommendedProjectsScreen({super.key, required this.onOpenProject});

  @override
  State<RecommendedProjectsScreen> createState() =>
      _RecommendedProjectsScreenState();
}

class _RecommendedProjectsScreenState extends State<RecommendedProjectsScreen> {
  static const _primary = Color(0xFF3157D5);
  static const _background = Color(0xFFF7F8FC);
  static const _muted = Color(0xFF687386);

  final _recommendationService = RecommendationService();

  RecommendationData? _data;
  List<ProjectRecommendation> _recommendations = [];

  bool _loading = true;
  bool _saving = false;
  bool _editing = false;

  String? _error;

  bool get _busy => _loading || _saving || _editing;

  @override
  void initState() {
    super.initState();
    _loadRecommendations();
  }

  @override
  void dispose() {
    _recommendationService.dispose();
    super.dispose();
  }

  Future<void> _handleError(Object error) async {
    if (!mounted) return;

    if (error is ApiException) {
      if (error.statusCode == 401 ||
          error.code == 'EMAIL_VERIFICATION_REQUIRED') {
        await SessionRecoveryService.recover(
          context: context,
          code: error.code ?? 'UNAUTHORIZED',
          message: error.message,
        );
      }

      if (!mounted) return;

      setState(() {
        _error = error.message;
      });
    } else {
      debugPrint('Recommendation error: $error');

      setState(() {
        _error = 'Unable to complete the request. Please try again.';
      });
    }
  }

  Future<bool> _loadRecommendations() async {
    if (!mounted) return false;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await RecommendationDataService.getRecommendations();

      if (!mounted) return false;

      final recommendations = await _recommendationService.recommendProjects(
        currentUserId: data.currentUserId,
        userSkills: data.userSkills,
        projects: data.projects,
        categoryPreferences: data.categoryPreferences,
        acceptedCollaboratorCounts: data.acceptedCollaboratorCounts,
        limit: 20,
      );

      if (!mounted) return false;

      setState(() {
        _data = data;
        _recommendations = recommendations;
      });

      return true;
    } catch (error) {
      await _handleError(error);
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _editSkills() async {
    if (!mounted || _busy || _data == null) return;

    final initialSkills = List<String>.from(_data!.userSkills);

    setState(() {
      _editing = true;
    });

    try {
      // Capture the navigator while the parent context is valid.
      final navigator = Navigator.of(context, rootNavigator: true);

      // Use an explicit DialogRoute so that we can wait for
      // both the result and the complete route teardown.
      final route = DialogRoute<List<String>>(
        context: context,
        barrierDismissible: true,
        builder: (_) => _EditSkillsDialog(initialSkills: initialSkills),
      );

      final updatedSkills = await navigator.push(route);

      // The result can arrive before the exit animation ends.
      // Wait until the dialog route has finished transitioning
      // and its overlay entries have been removed.
      await route.completed;

      if (!mounted || updatedSkills == null) return;

      setState(() {
        _editing = false;
        _saving = true;
        _error = null;
      });

      // Persist the validated skills in the backend.
      final savedSkills = await RecommendationDataService.updateSkills(
        updatedSkills,
      );

      if (!mounted) return;

      // Reflect the successfully persisted skills immediately.
      // This also preserves the saved skills in the UI if
      // refreshing recommendations subsequently fails.
      final previousData = _data;

      if (previousData != null) {
        setState(() {
          _data = RecommendationData(
            currentUserId: previousData.currentUserId,
            userSkills: savedSkills,
            categoryPreferences: previousData.categoryPreferences,
            acceptedCollaboratorCounts: previousData.acceptedCollaboratorCounts,
            projects: previousData.projects,
          );
        });
      }

      // Fetch fresh recommendation inputs and rerun inference.
      final refreshed = await _loadRecommendations();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            refreshed
                ? 'Personal skills updated successfully.'
                : 'Skills saved. Please refresh recommendations.',
          ),
        ),
      );
    } catch (error) {
      await _handleError(error);
    } finally {
      if (mounted) {
        setState(() {
          _editing = false;
          _saving = false;
        });
      }
    }
  }

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: _primary,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 34),
          SizedBox(height: 14),
          Text(
            'Find your next collaboration',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Personalized recommendations based on your '
            'skills, interests and project activity.',
            style: TextStyle(color: Colors.white70, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _skillsSection() {
    final skills = _data?.userSkills ?? [];

    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Your skills',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy || _data == null ? null : _editSkills,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit skills'),
                ),
              ],
            ),
            if (skills.isEmpty)
              const Text(
                'Add your skills to receive more relevant '
                'project recommendations.',
                style: TextStyle(color: _muted),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: skills
                    .map(
                      (skill) => Chip(
                        label: Text(skill),
                        backgroundColor: const Color(0xFFEEF2FF),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _recommendationCard(ProjectRecommendation recommendation) {
    final project = recommendation.project;

    final acceptedCount = _data?.acceptedCollaboratorCounts[project.id] ?? 0;

    final availablePositions = (project.teamSize - 1 - acceptedCount)
        .clamp(0, project.teamSize)
        .toInt();

    final matched = recommendation.matchedSkills;
    final missing = recommendation.missingSkills;
    final deadline = project.deadline;

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE9ECF2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    project.category,
                    style: const TextStyle(
                      color: _primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${recommendation.formattedPercentage} match',
                  style: const TextStyle(
                    color: Color(0xFF15803D),
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              project.title,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              project.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            LinearProgressIndicator(
              value: recommendation.score.clamp(0.0, 1.0).toDouble(),
              color: _primary,
              backgroundColor: const Color(0xFFE9ECF2),
              minHeight: 7,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 8),
            Text(
              '${recommendation.compatibilityLabel} compatibility',
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
            const Divider(height: 26),
            Text(
              'Matched skills: '
              '${matched.isEmpty ? "None" : matched.join(", ")}',
              style: const TextStyle(color: Color(0xFF15803D), height: 1.5),
            ),
            const SizedBox(height: 8),
            Text(
              'Missing skills: '
              '${missing.isEmpty ? "None" : missing.join(", ")}',
              style: const TextStyle(color: _muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            Text('Available positions: $availablePositions'),
            if (deadline != null) ...[
              const SizedBox(height: 6),
              Text(
                'Deadline: '
                '${MaterialLocalizations.of(context).formatMediumDate(deadline.toLocal())}',
                style: const TextStyle(color: _muted),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Engine: ${recommendation.engineLabel}',
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () {
                        widget.onOpenProject(context, project.id);
                      },
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('View project'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text('Recommended Projects'),
        actions: [
          IconButton(
            tooltip: 'Refresh recommendations',
            onPressed: _busy
                ? null
                : () async {
                    await _loadRecommendations();
                  },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            if (!_busy) {
              await _loadRecommendations();
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              _header(),
              const SizedBox(height: 18),
              _skillsSection(),
              const SizedBox(height: 18),
              if (_loading || _saving)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                Column(
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              await _loadRecommendations();
                            },
                      child: const Text('Try again'),
                    ),
                  ],
                )
              else if (_recommendations.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Column(
                    children: [
                      Icon(Icons.search_off_rounded, size: 48, color: _muted),
                      SizedBox(height: 12),
                      Text(
                        'No eligible projects found.',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'New recommendations will appear '
                        'when suitable projects become available.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _muted),
                      ),
                    ],
                  ),
                )
              else ...[
                Text(
                  'Recommended for you '
                  '(${_recommendations.length})',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                ..._recommendations.map(_recommendationCard),
              ],
              const SizedBox(height: 14),
              const Text(
                'Compatibility scores are estimates based on '
                'your skills and project activity, not guarantees '
                'of successful collaboration.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted, fontSize: 12, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// The dialog owns its form key and text controller.
// Its resources remain valid throughout the dialog lifecycle.
class _EditSkillsDialog extends StatefulWidget {
  final List<String> initialSkills;

  const _EditSkillsDialog({required this.initialSkills});

  @override
  State<_EditSkillsDialog> createState() => _EditSkillsDialogState();
}

class _EditSkillsDialogState extends State<_EditSkillsDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _controller;

  bool _closing = false;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(text: widget.initialSkills.join(', '));
  }

  @override
  void dispose() {
    // Dispose only when Flutter removes the dialog widget.
    _controller.dispose();

    super.dispose();
  }

  List<String> _parseSkills(String text) {
    final skills = <String, String>{};

    for (final item in text.split(RegExp(r'[,;\n]'))) {
      final skill = item.trim();

      if (skill.isNotEmpty) {
        skills.putIfAbsent(skill.toLowerCase(), () => skill);
      }
    }

    return skills.values.toList();
  }

  String? _validateSkills(String? value) {
    final skills = _parseSkills(value ?? '');

    if (skills.length > 30) {
      return 'Enter no more than 30 skills.';
    }

    if (skills.any((skill) => skill.length > 100)) {
      return 'Each skill must be at most 100 characters.';
    }

    return null;
  }

  void _save() {
    if (!mounted || _closing) return;

    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid) return;

    final skills = _parseSkills(_controller.text);

    // Prevent repeated Save taps during dismissal.
    setState(() {
      _closing = true;
    });

    // Dismiss the keyboard before closing the dialog.
    FocusScope.of(context).unfocus();

    // Return the result using the dialog's own context.
    Navigator.of(context).pop<List<String>>(skills);
  }

  void _cancel() {
    if (!mounted || _closing) return;

    setState(() {
      _closing = true;
    });

    FocusScope.of(context).unfocus();

    Navigator.of(context).pop<List<String>>();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Manage your skills'),
      scrollable: true,
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          enabled: !_closing,
          minLines: 3,
          maxLines: 6,
          maxLength: 3029,
          decoration: const InputDecoration(
            labelText: 'Your skills',
            hintText: 'Flutter, Python, MySQL',
            helperText: 'Separate skills with commas.',
            border: OutlineInputBorder(),
          ),
          validator: _validateSkills,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _closing ? null : _cancel,
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _closing ? null : _save,
          child: const Text('Save skills'),
        ),
      ],
    );
  }
}
