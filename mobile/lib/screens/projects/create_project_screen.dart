import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/utils/youtube_utils.dart';
import '../maps/location_picker_screen.dart';

import 'package:image_picker/image_picker.dart';

import '../../services/media_picker_service.dart';
import '../../services/media_service.dart';

import '../../services/project_service.dart';

class CreateProjectScreen extends StatefulWidget {
  const CreateProjectScreen({super.key});

  @override
  State<CreateProjectScreen> createState() => _CreateProjectScreenState();
}

class _CreateProjectScreenState extends State<CreateProjectScreen> {
  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _skillsController = TextEditingController();
  final _locationController = TextEditingController();

  String _selectedCategory = 'PROGRAMMING';
  int _teamSize = 4;
  DateTime? _selectedDeadline;
  final _youtubeController = TextEditingController();
  LatLng? _selectedLocation;
  bool _isSubmitting = false;
  bool _addCover = false;

  final List<Map<String, String>> _categories = [
    {'value': 'RESEARCH', 'label': 'Research'},
    {'value': 'PROGRAMMING', 'label': 'Programming'},
    {'value': 'ACADEMIC', 'label': 'Academic'},
    {'value': 'STARTUP', 'label': 'Startup'},
    {'value': 'CREATIVE', 'label': 'Creative'},
    {'value': 'TECHNICAL', 'label': 'Technical'},
    {'value': 'OTHER', 'label': 'Other'},
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _skillsController.dispose();
    _locationController.dispose();
    _youtubeController.dispose();
    super.dispose();
  }

  Future<void> _pickMapLocation() async {
    if (_isSubmitting) return;
    final selected = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LocationPickerScreen(initialLocation: _selectedLocation),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => _selectedLocation = selected);
  }

  Future<void> _selectDeadline() async {
    final now = DateTime.now();

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDeadline ?? now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );

    if (selectedDate != null && mounted) {
      setState(() {
        _selectedDeadline = selectedDate;
      });
    }
  }

  Future<void> _submitProject() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final skills = _skillsController.text
        .split(',')
        .map((skill) => skill.trim())
        .where((skill) => skill.isNotEmpty)
        .toSet()
        .toList();

    if (skills.isEmpty || skills.length > 20) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter between 1 and 20 unique skills.')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final createdProject = await ProjectService.createProject(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        category: _selectedCategory,
        skills: skills,
        location: _locationController.text.trim().isEmpty
            ? null
            : _locationController.text.trim(),
        latitude: _selectedLocation?.latitude,
        longitude: _selectedLocation?.longitude,
        youtubeVideoId: YouTubeUtils.extractVideoId(_youtubeController.text),
        teamSize: _teamSize,
        deadline: _selectedDeadline?.toUtc().toIso8601String(),
      );

      if (!mounted) return;
      var result = createdProject;
      String message = 'Project created successfully!';
      if (_addCover) {
        try {
          final media = await MediaPickerService.pickImage(
            source: ImageSource.gallery,
          );
          if (media != null && mounted) {
            await MediaService.uploadProjectCover(
              projectId: createdProject.id,
              media: media,
            );
            result = await ProjectService.getProjectById(createdProject.id);
          }
        } catch (_) {
          message = 'Project created. Cover could not be confirmed; manage it in Project Details.';
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );

      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF3157D5), size: 21),
        const SizedBox(width: 9),
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Color(0xFF172033),
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    String? helper,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE0E5EF)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF3157D5), width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: const Text(
          'Create Project',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'Bring your idea to life.',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172033),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tell others about your project and find '
              'the right people to work with you.',
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 26),

            _buildSectionTitle(
              'Project Information',
              Icons.description_outlined,
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _titleController,
              maxLength: 191,
              decoration: _inputDecoration(
                label: 'Project Title',
                hint: 'Enter your project title',
              ),
              validator: (value) {
                final text = value?.trim() ?? '';

                if (text.length < 3) {
                  return 'Title must contain at least 3 characters.';
                }

                return null;
              },
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _descriptionController,
              maxLines: 5,
              maxLength: 2000,
              decoration: _inputDecoration(
                label: 'Project Description',
                hint: 'Explain your project idea and objectives...',
              ),
              validator: (value) {
                final text = value?.trim() ?? '';

                if (text.length < 20) {
                  return 'Description must contain at least 20 characters.';
                }

                return null;
              },
            ),
            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              decoration: _inputDecoration(
                label: 'Project Category',
                hint: 'Select category',
              ),
              items: _categories.map((category) {
                return DropdownMenuItem<String>(
                  value: category['value'],
                  child: Text(category['label']!),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() {
                    _selectedCategory = value;
                  });
                }
              },
            ),

            const SizedBox(height: 28),

            _buildSectionTitle('Required Skills', Icons.code_rounded),
            const SizedBox(height: 8),
            const Text(
              'Enter the skills your team members should have. '
              'Separate each skill with a comma.',
              style: TextStyle(fontSize: 13, color: Colors.grey, height: 1.4),
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _skillsController,
              maxLines: 3,
              decoration: _inputDecoration(
                label: 'Required Skills',
                hint: 'Flutter, Dart, Node.js',
                helper: 'Example: Flutter, Dart, Node.js',
              ),
              validator: (value) {
                final skills = (value ?? '')
                    .split(',')
                    .map((skill) => skill.trim())
                    .where((skill) => skill.isNotEmpty)
                    .toSet();

                if (skills.isEmpty) {
                  return 'Enter at least one required skill.';
                }

                if (skills.length > 20) {
                  return 'You can enter at most 20 unique skills.';
                }

                if (skills.any((skill) => skill.length > 100)) {
                  return 'Each skill must be 100 characters or fewer.';
                }

                return null;
              },
            ),

            const SizedBox(height: 28),

            _buildSectionTitle('Team Information', Icons.groups_outlined),
            const SizedBox(height: 16),

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE0E5EF)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Maximum Team Size',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      IconButton(
                        onPressed: _teamSize > 2
                            ? () {
                                setState(() {
                                  _teamSize--;
                                });
                              }
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            '$_teamSize Members',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF3157D5),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _teamSize < 50
                            ? () {
                                setState(() {
                                  _teamSize++;
                                });
                              }
                            : null,
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                  Text(
                    'Including you as the project owner. '
                    'Choose between 2 and 50 members.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),

            _buildSectionTitle('Additional Information', Icons.info_outline),
            const SizedBox(height: 16),

            TextFormField(
              controller: _locationController,
              maxLength: 191,
              decoration: _inputDecoration(
                label: 'Location (Optional)',
                hint: 'e.g. Chittagong, Bangladesh',
              ),
            ),
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _isSubmitting ? null : _pickMapLocation,
              icon: const Icon(Icons.map_outlined),
              label: Text(
                _selectedLocation == null
                    ? 'Select location on map (Optional)'
                    : 'Change map location',
              ),
            ),
            if (_selectedLocation != null) ...[
              Text(
                'Coordinates: ${_selectedLocation!.latitude.toStringAsFixed(6)}, '
                '${_selectedLocation!.longitude.toStringAsFixed(6)}',
              ),
              TextButton.icon(
                onPressed: _isSubmitting
                    ? null
                    : () {
                        setState(() => _selectedLocation = null);
                      },
                icon: const Icon(Icons.location_off_outlined),
                label: const Text('Remove map location'),
              ),
            ],
            const Text(
              'Only select a location you want to share with other users.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _youtubeController,
              enabled: !_isSubmitting,
              keyboardType: TextInputType.url,
              validator: YouTubeUtils.validateOptionalUrl,
              decoration: _inputDecoration(
                label: 'YouTube video (Optional)',
                hint: 'Paste a YouTube video link',
              ),
            ),
            TextButton.icon(
              onPressed: _isSubmitting
                  ? null
                  : () {
                      _youtubeController.clear();
                    },
              icon: const Icon(Icons.clear),
              label: const Text('Remove video'),
            ),
            const SizedBox(height: 12),

            InkWell(
              onTap: _selectDeadline,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: _inputDecoration(
                  label: 'Project Deadline (Optional)',
                  hint: 'Select a deadline',
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _selectedDeadline == null
                            ? 'No deadline selected'
                            : '${_selectedDeadline!.day.toString().padLeft(2, '0')}/'
                                  '${_selectedDeadline!.month.toString().padLeft(2, '0')}/'
                                  '${_selectedDeadline!.year}',
                        style: TextStyle(
                          color: _selectedDeadline == null
                              ? Colors.grey
                              : Colors.black87,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.calendar_month_outlined,
                      color: Color(0xFF3157D5),
                    ),
                  ],
                ),
              ),
            ),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Add a cover image'),
              subtitle: const Text(
                'Choose an image after the project is created.',
              ),
              value: _addCover,
              onChanged: _isSubmitting
                  ? null
                  : (value) => setState(() => _addCover = value),
            ),
            const SizedBox(height: 32),

            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: _isSubmitting ? null : _submitProject,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.add_rounded),
                label: Text(
                  _isSubmitting ? 'Creating Project...' : 'Create Project',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF3157D5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
