import 'package:flutter/material.dart';

import '../../services/moderation_service.dart';

class ReportDialog extends StatefulWidget {
  final String targetType;
  final String targetId;
  final String targetLabel;

  const ReportDialog({
    super.key,
    required this.targetType,
    required this.targetId,
    required this.targetLabel,
  });

  static Future<bool> show(
    BuildContext context, {
    required String targetType,
    required String targetId,
    required String targetLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ReportDialog(
        targetType: targetType,
        targetId: targetId,
        targetLabel: targetLabel,
      ),
    );

    if (result == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report submitted successfully.')),
      );
    }

    return result == true;
  }

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  final _formKey = GlobalKey<FormState>();

  final _descriptionController = TextEditingController();

  String? _reason;
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate() || _reason == null) {
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ModerationService.createReport(
        targetType: widget.targetType,
        targetId: widget.targetId,
        reason: _reason!,
        description: _descriptionController.text,
      );

      if (!mounted) return;

      setState(() => _submitting = false);
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _submitting = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.targetType == 'PROJECT' ? 'project' : 'user';

    final colors = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        icon: Icon(Icons.flag_outlined, color: colors.error),
        title: Text('Report $target'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.targetLabel,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tell us why you are reporting this content. '
                    'Your report will be reviewed by an administrator.',
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    initialValue: _reason,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Report reason',
                      border: OutlineInputBorder(),
                    ),
                    items: ModerationService.reportReasons.entries
                        .map(
                          (entry) => DropdownMenuItem<String>(
                            value: entry.key,
                            child: Text(
                              entry.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _submitting
                        ? null
                        : (value) {
                            setState(() {
                              _reason = value;
                              _error = null;
                            });
                          },
                    validator: (value) {
                      if (value == null) {
                        return 'Please select a reason';
                      }

                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _descriptionController,
                    enabled: !_submitting,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 2000,
                    decoration: InputDecoration(
                      labelText: _reason == 'OTHER'
                          ? 'Description (required)'
                          : 'Description (optional)',
                      alignLabelWithHint: true,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';

                      if (_reason == 'OTHER' && text.length < 3) {
                        return 'Please explain your reason';
                      }

                      if (text.isNotEmpty && text.length < 3) {
                        return 'Enter at least 3 characters';
                      }

                      return null;
                    },
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: colors.error)),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Submit report'),
          ),
        ],
      ),
    );
  }
}
