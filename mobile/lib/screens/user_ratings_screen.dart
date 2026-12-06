import 'dart:async';

import 'package:flutter/material.dart';

import '../models/rating.dart';
import '../services/rating_service.dart';
import '../services/socket_service.dart';
import '../services/secure_storage_service.dart';
import '../services/session_recovery_service.dart';

class RatingSummaryCard extends StatefulWidget {
  final String userId;

  const RatingSummaryCard({super.key, required this.userId});

  @override
  State<RatingSummaryCard> createState() => _RatingSummaryCardState();
}

class _RatingSummaryCardState extends State<RatingSummaryCard> {
  late Future<UserRatingsResult> _future;

  late final SocketService _ratingSocket;
  Timer? _ratingTimer;

  void _connectRatings() {
    _ratingSocket = SocketService(
      getToken: SecureStorageService.getToken,
      onChanged: (_, _, _) {},
      onConnected: _scheduleRatingRefresh,
      onRatingChanged: (projectId, recipientId) {
        if (recipientId == widget.userId) _scheduleRatingRefresh();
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
      _refresh();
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
    _future = _fetchRatings();
    _connectRatings();
  }

  @override
  void didUpdateWidget(covariant RatingSummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.userId != widget.userId) {
      _future = _fetchRatings();
    }
  }

  Future<UserRatingsResult> _fetchRatings() {
    return RatingService.getUserRatings(userId: widget.userId, limit: 1);
  }

  void _refresh() {
    setState(() {
      _future = _fetchRatings();
    });
  }

  Future<void> _openRatings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UserRatingsScreen(userId: widget.userId),
      ),
    );

    if (mounted) {
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: FutureBuilder<UserRatingsResult>(
        future: _future,
        builder: (context, snapshot) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Collaborator Ratings',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator()
              else if (snapshot.hasError)
                TextButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Unable to load ratings. Retry'),
                )
              else if (snapshot.hasData)
                _RatingSummary(summary: snapshot.data!.summary),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openRatings,
                  icon: const Icon(Icons.reviews_outlined),
                  label: const Text('View Received Ratings'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF3157D5),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RatingSummary extends StatelessWidget {
  final RatingSummary summary;

  const _RatingSummary({required this.summary});

  @override
  Widget build(BuildContext context) {
    final average = summary.averageRating;

    return Row(
      children: [
        const Icon(Icons.star_rounded, color: Colors.amber, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                average == null
                    ? 'No ratings yet'
                    : '${average.toStringAsFixed(2)} / 5',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${summary.totalRatings} received ratings',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class UserRatingsScreen extends StatefulWidget {
  final String userId;

  const UserRatingsScreen({super.key, required this.userId});

  @override
  State<UserRatingsScreen> createState() => _UserRatingsScreenState();
}

class _UserRatingsScreenState extends State<UserRatingsScreen> {
  UserRatingsResult? _result;
  bool _isLoading = true;
  String? _errorMessage;
  int _requestedPage = 1;
  int _requestVersion = 0;

  late final SocketService _ratingSocket;
  Timer? _ratingTimer;

  void _connectRatings() {
    _ratingSocket = SocketService(
      getToken: SecureStorageService.getToken,
      onChanged: (_, _, _) {},
      onConnected: _scheduleRatingRefresh,
      onRatingChanged: (projectId, recipientId) {
        if (recipientId == widget.userId) _scheduleRatingRefresh();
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
      if (_isLoading) {
        _scheduleRatingRefresh();
        return;
      }
      unawaited(_loadRatings(_requestedPage));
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
    unawaited(_loadRatings(1));
  }

  Future<void> _loadRatings(int page) async {
    if (!mounted) return;
    final request = ++_requestVersion;
    setState(() {
      _requestedPage = page;
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      var result = await RatingService.getUserRatings(
        userId: widget.userId,
        page: page,
        limit: 10,
      );

      if (page > 1 && result.ratings.isEmpty) {
        result = await RatingService.getUserRatings(
          userId: widget.userId,
          page: 1,
          limit: 10,
        );
      }

      if (!mounted || request != _requestVersion) return;

      setState(() {
        _result = result;
        _requestedPage = result.pagination.currentPage;
      });
    } catch (error) {
      if (!mounted || request != _requestVersion) return;

      setState(() {
        _errorMessage = error.toString();
      });
    } finally {
      if (mounted && request == _requestVersion) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildRatingCard(Rating rating) {
    final date = rating.createdAt.toLocal();

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              rating.reviewer.fullName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              '@${rating.reviewer.username}',
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                ...List.generate(
                  5,
                  (index) => Icon(
                    index < rating.score
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: Colors.amber,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${rating.score}/5',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Project: ${rating.project.title}',
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                color: Color(0xFF3157D5),
              ),
            ),
            if (rating.review?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 10),
              Text(
                rating.review!,
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              '${date.day}/${date.month}/${date.year}',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPagination(UserRatingsResult result) {
    final pagination = result.pagination;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton.icon(
          onPressed: pagination.currentPage > 1
              ? () => _loadRatings(pagination.currentPage - 1)
              : null,
          icon: const Icon(Icons.chevron_left),
          label: const Text('Previous'),
        ),
        Text(
          '${pagination.currentPage} / '
          '${pagination.totalPages}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        TextButton(
          onPressed: pagination.hasNextPage
              ? () => _loadRatings(pagination.currentPage + 1)
              : null,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [Text('Next'), Icon(Icons.chevron_right)],
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 12),
              const Text(
                'Unable to load ratings.',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _loadRatings(_requestedPage),
                child: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    }

    final result = _result;

    if (result == null) {
      return const Center(child: Text('No ratings available.'));
    }

    return RefreshIndicator(
      onRefresh: () => _loadRatings(1),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.user.fullName,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text('@${result.user.username}'),
                const SizedBox(height: 16),
                _RatingSummary(summary: result.summary),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Received Reviews',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          if (result.ratings.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: Text('No received ratings yet.')),
            ),
          ...result.ratings.map(_buildRatingCard),
          if (result.pagination.totalPages > 1) _buildPagination(result),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text('Received Ratings'),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _isLoading ? null : () => _loadRatings(1),
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh ratings',
          ),
        ],
      ),
      body: _buildBody(),
    );
  }
}
