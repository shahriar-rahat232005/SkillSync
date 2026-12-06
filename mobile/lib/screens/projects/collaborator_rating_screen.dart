import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/rating.dart';
import '../../services/rating_service.dart';
import '../../services/socket_service.dart';
import '../../services/secure_storage_service.dart';
import '../../services/session_recovery_service.dart';

class CollaboratorRatingScreen extends StatefulWidget {
  final String projectId;
  final String projectTitle;

  const CollaboratorRatingScreen({
    super.key,
    required this.projectId,
    required this.projectTitle,
  });

  @override
  State<CollaboratorRatingScreen> createState() =>
      _CollaboratorRatingScreenState();
}

class _CollaboratorRatingScreenState extends State<CollaboratorRatingScreen> {
  static const Color _primaryColor = Color(0xFF3157D5);
  static const Color _textColor = Color(0xFF172033);
  static const Color _mutedColor = Color(0xFF687386);
  static const Color _borderColor = Color(0xFFE9ECF2);

  RatingCandidatesResult? _result;
  bool _isLoading = true;
  String? _error;
  bool _isSubmitting = false;

  late final SocketService _ratingSocket;
  Timer? _ratingTimer;

  void _connectRatings() {
    _ratingSocket = SocketService(
      getToken: SecureStorageService.getToken,
      onChanged: (_, _, _) {},
      onConnected: _scheduleRatingRefresh,
      onRatingChanged: (projectId, recipientId) {
        if (projectId == widget.projectId) _scheduleRatingRefresh();
      },
      onSessionEnded: (code, message) {
        if (!mounted) return;
        unawaited(_recoverRatingSession(code, message));
      },
    );
    unawaited(_ratingSocket.connect());
  }

  Future<void> _recoverRatingSession(String code, String message) async {
    await SessionRecoveryService.recover(
      context: context,
      code: code,
      message: message,
    );
  }

  void _scheduleRatingRefresh() {
    if (!mounted) return;
    _ratingTimer?.cancel();
    _ratingTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (_isSubmitting || _isLoading) {
        _scheduleRatingRefresh();
        return;
      }
      unawaited(_loadCandidates());
    });
  }

  @override
  void dispose() {
    _ratingTimer?.cancel();
    _ratingSocket.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _connectRatings();
    unawaited(_loadCandidates());
  }

  Future<void> _loadCandidates() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final result = await RatingService.getRatingCandidates(
        projectId: widget.projectId,
      );
      if (!mounted) return;
      setState(() => _result = result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Collect and submit or update a rating for an eligible collaborator.
  Future<void> _rateCollaborator(
    RatingCandidate candidate, {
    bool editing = false,
  }) async {
    if (_isSubmitting ||
        _isLoading ||
        _error != null ||
        _result?.status != 'COMPLETED' ||
        candidate.hasRated != editing) {
      return;
    }
    final existing = candidate.existingRating;
    setState(() => _isSubmitting = true);
    try {
      final input = await showDialog<_RatingInput>(
        context: context,
        builder: (_) => _RatingDialog(candidate: candidate, editing: editing),
      );
      if (!mounted || input == null) return;
      if (editing && existing != null) {
        await RatingService.updateRating(
          ratingId: existing.id,
          score: input.score,
          review: input.review,
        );
      } else {
        await RatingService.createRating(
          projectId: widget.projectId,
          recipientId: candidate.id,
          score: input.score,
          review: input.review,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            editing
                ? 'Rating updated successfully.'
                : 'Rating submitted successfully.',
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadCandidates();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      // Refresh in case the server saved the rating before a timeout.
      await _loadCandidates();
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // Confirm and delete a rating previously submitted by the current user.
  Future<void> _deleteRating(RatingCandidate candidate) async {
    final rating = candidate.existingRating;
    if (_isSubmitting ||
        _isLoading ||
        _error != null ||
        _result?.status != 'COMPLETED' ||
        rating == null) {
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Delete Rating?'),
          content: Text(
            'Delete your rating for ${candidate.fullName}? This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await RatingService.deleteRating(ratingId: rating.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rating deleted successfully.'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadCandidates();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _loadCandidates();
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _buildCandidate(RatingCandidate candidate) {
    final rating = candidate.existingRating;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                backgroundColor: Color(0xFFF0F3FF),
                child: Icon(Icons.person_outline, color: _primaryColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      candidate.fullName,
                      style: const TextStyle(
                        color: _textColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      '@${candidate.username}',
                      style: const TextStyle(color: _mutedColor, fontSize: 13),
                    ),
                    Text(
                      candidate.isOwner ? 'Project owner' : 'Team member',
                      style: const TextStyle(
                        color: _primaryColor,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: _borderColor),
          if (rating == null) ...[
            const Text('Not rated yet', style: TextStyle(color: _mutedColor)),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting
                    ? null
                    : () => _rateCollaborator(candidate),
                icon: const Icon(Icons.star_outline),
                label: const Text('Rate collaborator'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ] else ...[
            const Text(
              'Your rating',
              style: TextStyle(color: _textColor, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 3,
              children: [
                for (var i = 1; i <= 5; i++)
                  Icon(
                    i <= rating.score ? Icons.star : Icons.star_border,
                    color: Colors.amber.shade700,
                    size: 23,
                  ),
                Text(
                  '${rating.score}/5',
                  style: const TextStyle(color: _mutedColor),
                ),
              ],
            ),
            if (rating.review?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(
                rating.review!,
                style: const TextStyle(color: _mutedColor, height: 1.5),
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'Already rated',
              style: TextStyle(color: Color(0xFF21864B)),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _isSubmitting
                      ? null
                      : () => _rateCollaborator(candidate, editing: true),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit Rating'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primaryColor,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _isSubmitting
                      ? null
                      : () => _deleteRating(candidate),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete Rating'),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMessage(IconData icon, String message, {bool retry = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 42, color: _mutedColor),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _mutedColor, height: 1.5),
          ),
          if (retry) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isSubmitting ? null : _loadCandidates,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: OutlinedButton.styleFrom(foregroundColor: _primaryColor),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text(
          'Rate Collaborators',
          style: TextStyle(color: _textColor, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _primaryColor))
          : RefreshIndicator(
              color: _primaryColor,
              onRefresh: () async {
                if (!_isSubmitting) await _loadCandidates();
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          result?.project.title ?? widget.projectTitle,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: _textColor,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Rate the collaborators you worked with on this project.',
                          style: TextStyle(color: _mutedColor, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_isSubmitting)
                    const LinearProgressIndicator(color: _primaryColor),
                  if (_error != null)
                    _buildMessage(Icons.error_outline, _error!, retry: true)
                  else if (result == null)
                    _buildMessage(
                      Icons.error_outline,
                      'Unable to load collaborators.',
                      retry: true,
                    )
                  else if (result.status != 'COMPLETED')
                    _buildMessage(
                      Icons.info_outline,
                      'Ratings are available only for completed projects.',
                    )
                  else if (result.candidates.isEmpty)
                    _buildMessage(
                      Icons.groups_outlined,
                      'No eligible collaborators found.',
                    )
                  else ...[
                    Text(
                      'Collaborators (${result.candidates.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: _textColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...result.candidates.map(_buildCandidate),
                  ],
                ],
              ),
            ),
    );
  }
}

// Input returned by the rating dialog.
class _RatingInput {
  final int score;
  final String review;
  const _RatingInput(this.score, this.review);
}

class _RatingDialog extends StatefulWidget {
  final RatingCandidate candidate;
  final bool editing;
  const _RatingDialog({required this.candidate, required this.editing});

  @override
  State<_RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends State<_RatingDialog> {
  late final TextEditingController _reviewController;
  int _score = 0;

  @override
  void initState() {
    super.initState();
    final existing = widget.editing ? widget.candidate.existingRating : null;
    _score = existing?.score ?? 0;
    _reviewController = TextEditingController(text: existing?.review ?? '');
  }

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.editing
            ? 'Edit rating for ${widget.candidate.fullName}'
            : 'Rate ${widget.candidate.fullName}',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Select a rating from 1 to 5 stars.'),
          const SizedBox(height: 12),
          Wrap(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i ${i == 1 ? 'star' : 'stars'}',
                  onPressed: () => setState(() => _score = i),
                  icon: Icon(
                    i <= _score ? Icons.star : Icons.star_border,
                    color: Colors.amber.shade700,
                    size: 28,
                  ),
                ),
            ],
          ),
          Text(_score == 0 ? 'No rating selected' : '$_score/5'),
          const SizedBox(height: 16),
          TextField(
            controller: _reviewController,
            maxLength: 500,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Review (optional)',
              hintText: 'Describe your collaboration experience...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _score == 0
              ? null
              : () {
                  if (_reviewController.text.trim().length > 500) return;
                  Navigator.pop(
                    context,
                    _RatingInput(_score, _reviewController.text.trim()),
                  );
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF3157D5),
            foregroundColor: Colors.white,
          ),
          child: Text(widget.editing ? 'Save Changes' : 'Submit Rating'),
        ),
      ],
    );
  }
}
