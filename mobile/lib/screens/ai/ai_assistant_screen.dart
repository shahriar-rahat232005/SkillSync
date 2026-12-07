import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/ai_generation_result.dart';
import '../../services/ai/generative_ai_service.dart';
import '../../services/api_service.dart';
import '../../services/session_recovery_service.dart';

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  static const Color _primaryColor = Color(0xFF3157D5);
  static const Color _backgroundColor = Color(0xFFF7F8FC);
  static const Color _textColor = Color(0xFF172033);
  static const Color _mutedColor = Color(0xFF687386);

  static const Map<String, String> _categories = {
    'RESEARCH': 'Research',
    'PROGRAMMING': 'Programming',
    'ACADEMIC': 'Academic',
    'STARTUP': 'Startup',
    'CREATIVE': 'Creative',
    'TECHNICAL': 'Technical',
    'OTHER': 'Other',
  };

  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _skillsController = TextEditingController();
  final _teamSizeController = TextEditingController();
  final _contextController = TextEditingController();

  AiAction _action = AiAction.projectIdeas;

  String? _category;

  bool _isGenerating = false;

  bool _consent = false;

  String? _errorMessage;

  AiGenerationResult? _result;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _skillsController.dispose();
    _teamSizeController.dispose();
    _contextController.dispose();

    super.dispose();
  }

  List<String> _getSkills() {
    return _skillsController.text
        .split(RegExp(r'[,;\n]'))
        .map((skill) => skill.trim())
        .where((skill) => skill.isNotEmpty)
        .toSet()
        .toList();
  }

  IconData _actionIcon(AiAction action) {
    switch (action) {
      case AiAction.projectIdeas:
        return Icons.lightbulb_outline_rounded;

      case AiAction.improveDescription:
        return Icons.edit_note_rounded;

      case AiAction.suggestSkills:
        return Icons.psychology_outlined;

      case AiAction.suggestRoles:
        return Icons.groups_outlined;

      case AiAction.projectRoadmap:
        return Icons.route_rounded;
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _generate() async {
    if (_isGenerating) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (!_consent) {
      _showMessage('Please acknowledge the AI privacy notice.');
      return;
    }

    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final additionalContext = _contextController.text.trim();
    final skills = _getSkills();

    if (_action == AiAction.projectIdeas &&
        title.isEmpty &&
        description.isEmpty &&
        additionalContext.isEmpty &&
        skills.isEmpty &&
        _category == null) {
      _showMessage('Provide a category, skills or project interests.');
      return;
    }

    if (_action != AiAction.projectIdeas &&
        _action != AiAction.improveDescription &&
        title.isEmpty &&
        description.isEmpty) {
      _showMessage('Provide a project title or description.');
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isGenerating = true;
      _errorMessage = null;
      _result = null;
    });

    try {
      final result = await GenerativeAiService.generate(
        action: _action,
        title: title,
        description: description,
        category: _category,
        skills: skills,
        teamSize: int.tryParse(_teamSizeController.text.trim()),
        context: additionalContext,
      );

      if (!mounted) return;

      setState(() {
        _result = result;
      });
    } on ApiException catch (error) {
      if (!mounted) return;

      if (error.statusCode == 401 ||
          error.code == 'EMAIL_VERIFICATION_REQUIRED') {
        await SessionRecoveryService.recover(
          context: context,
          code: error.code ?? 'UNAUTHORIZED',
          message: error.message,
        );
      } else {
        final retryAfter = error.retryAfterSeconds;

        setState(() {
          _errorMessage = retryAfter != null && retryAfter > 0
              ? '${error.message}\nTry again in approximately $retryAfter seconds.'
              : error.message;
        });
      }
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Unable to generate AI content. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  Future<void> _copyResponse() async {
    final result = _result;

    if (result == null) return;

    try {
      await Clipboard.setData(ClipboardData(text: result.text));

      _showMessage('AI response copied.');
    } catch (_) {
      _showMessage('Unable to copy. You can select the response manually.');
    }
  }

  void _clearForm() {
    if (_isGenerating) return;

    _titleController.clear();
    _descriptionController.clear();
    _skillsController.clear();
    _teamSizeController.clear();
    _contextController.clear();

    setState(() {
      _action = AiAction.projectIdeas;
      _category = null;
      _result = null;
      _errorMessage = null;
      _consent = false;
    });

    _formKey.currentState?.reset();
  }

  InputDecoration _decoration(String label, {String? hint, IconData? icon}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null ? null : Icon(icon),
      filled: true,
      fillColor: Colors.white,
      alignLabelWithHint: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE4E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryColor),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: _primaryColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 36),
          SizedBox(height: 16),
          Text(
            'Turn ideas into action.',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Plan better projects with your AI-powered '
            'collaboration assistant.',
            style: TextStyle(color: Colors.white70, height: 1.5, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyNotice() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: CheckboxListTile(
        value: _consent,
        onChanged: _isGenerating
            ? null
            : (value) {
                setState(() {
                  _consent = value ?? false;
                });
              },
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text(
          'AI privacy notice',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: const Text(
          'Your submitted project information is sent '
          'to Google Gemini. Free-tier content may be '
          'used to improve Google products. Do not '
          'include passwords, personal contact details, '
          'confidential information or private messages.',
          style: TextStyle(fontSize: 12, height: 1.5),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFB91C1C)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Color(0xFFB91C1C), height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResponse() {
    final result = _result!;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE9ECF2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, color: _primaryColor),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Generated response',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _textColor,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy response',
                onPressed: _copyResponse,
                icon: const Icon(Icons.copy_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            result.action.label,
            style: const TextStyle(
              color: _primaryColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Divider(height: 24),

          if (result.truncated) ...[
            const Text(
              'The response reached its output limit '
              'and may be incomplete.',
              style: TextStyle(color: Colors.deepOrange, fontSize: 13),
            ),
            const SizedBox(height: 12),
          ],

          SelectableText(
            result.text,
            style: const TextStyle(
              color: _textColor,
              fontSize: 14,
              height: 1.7,
            ),
          ),

          const Divider(height: 28),

          Text(
            'Model: ${result.model}',
            style: const TextStyle(color: _mutedColor, fontSize: 11),
          ),
          const SizedBox(height: 5),
          Text(
            'Tokens used: ${result.totalTokens}',
            style: const TextStyle(color: _mutedColor, fontSize: 11),
          ),
          const SizedBox(height: 12),
          const Text(
            'AI-generated suggestions may contain errors. '
            'Review the information before using it.',
            style: TextStyle(color: _mutedColor, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        title: const Text('SkillSync AI'),
        actions: [
          IconButton(
            tooltip: 'Clear form',
            onPressed: _isGenerating ? null : _clearForm,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 24),

                    DropdownButtonFormField<AiAction>(
                      initialValue: _action,
                      isExpanded: true,
                      decoration: _decoration('Choose an AI feature'),
                      items: AiAction.values.map((action) {
                        return DropdownMenuItem(
                          value: action,
                          child: Row(
                            children: [
                              Icon(
                                _actionIcon(action),
                                size: 19,
                                color: _primaryColor,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  action.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: _isGenerating
                          ? null
                          : (value) {
                              if (value == null) return;

                              setState(() {
                                _action = value;
                                _result = null;
                                _errorMessage = null;
                              });
                            },
                    ),

                    const SizedBox(height: 10),
                    Text(
                      _action.description,
                      style: const TextStyle(
                        color: _mutedColor,
                        height: 1.5,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 20),

                    TextFormField(
                      controller: _titleController,
                      enabled: !_isGenerating,
                      maxLength: 191,
                      decoration: _decoration(
                        'Project title (optional)',
                        hint: 'Enter your project title',
                        icon: Icons.title_rounded,
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _descriptionController,
                      enabled: !_isGenerating,
                      minLines: 3,
                      maxLines: 6,
                      maxLength: 3000,
                      decoration: _decoration(
                        _action == AiAction.improveDescription
                            ? 'Project description *'
                            : 'Project description (optional)',
                        hint: 'Describe your project idea',
                      ),
                      validator: (value) {
                        if (_action == AiAction.improveDescription &&
                            (value ?? '').trim().isEmpty) {
                          return 'Enter a project description.';
                        }

                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    DropdownButtonFormField<String>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: _decoration(
                        'Project category (optional)',
                        icon: Icons.category_outlined,
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('Not specified'),
                        ),
                        ..._categories.entries.map(
                          (entry) => DropdownMenuItem<String>(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                        ),
                      ],
                      onChanged: _isGenerating
                          ? null
                          : (value) {
                              setState(() {
                                _category = value;
                              });
                            },
                    ),
                    const SizedBox(height: 20),

                    TextFormField(
                      controller: _skillsController,
                      enabled: !_isGenerating,
                      decoration: _decoration(
                        'Skills (optional)',
                        hint: 'Flutter, Node.js, MySQL',
                        icon: Icons.code_rounded,
                      ),
                      maxLength: 2019,
                      validator: (_) {
                        final skills = _getSkills();

                        if (skills.length > 20) {
                          return 'Enter no more than 20 skills.';
                        }

                        if (skills.any((skill) => skill.length > 100)) {
                          return 'Each skill must be at most '
                              '100 characters.';
                        }

                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    TextFormField(
                      controller: _teamSizeController,
                      enabled: !_isGenerating,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      decoration: _decoration(
                        'Team size (optional)',
                        hint: '3',
                        icon: Icons.groups_outlined,
                      ),
                      validator: (value) {
                        if ((value ?? '').trim().isEmpty) {
                          return null;
                        }

                        final size = int.tryParse(value!);

                        if (size == null || size < 1 || size > 100) {
                          return 'Enter a team size from 1 to 100.';
                        }

                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    TextFormField(
                      controller: _contextController,
                      enabled: !_isGenerating,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 1000,
                      decoration: _decoration(
                        'Additional context (optional)',
                        hint:
                            'University project, preferred '
                            'technologies, goals...',
                      ),
                    ),
                    const SizedBox(height: 16),

                    _buildPrivacyNotice(),
                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _isGenerating ? null : _generate,
                        icon: _isGenerating
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.auto_awesome_rounded),
                        label: Text(
                          _isGenerating ? 'Generating...' : 'Generate with AI',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _primaryColor,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),

                    if (_isGenerating) ...[
                      const SizedBox(height: 14),
                      const Center(
                        child: Text(
                          'Preparing your AI response...',
                          style: TextStyle(color: _mutedColor, fontSize: 13),
                        ),
                      ),
                    ],

                    if (_errorMessage != null) ...[
                      const SizedBox(height: 20),
                      _buildError(),
                    ],

                    if (_result != null) ...[
                      const SizedBox(height: 24),
                      _buildResponse(),
                    ],

                    const SizedBox(height: 24),

                    const Center(
                      child: Text(
                        'Powered by Google Gemini',
                        style: TextStyle(color: _mutedColor, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
