
import 'package:flutter/material.dart';

import '../../models/join_request.dart';
import '../../services/join_request_service.dart';

class JoinRequestsScreen extends StatefulWidget {
  final String projectId;
  final String projectTitle;

  const JoinRequestsScreen({
    super.key,
    required this.projectId,
    required this.projectTitle,
  });

  @override
  State<JoinRequestsScreen> createState() =>
      _JoinRequestsScreenState();
}

class _JoinRequestsScreenState extends State<JoinRequestsScreen> {
  static const Color _primaryColor = Color(0xFF3157D5);
  static const Color _textColor = Color(0xFF172033);
  static const Color _mutedColor = Color(0xFF687386);

  bool _isLoading = true;
  String? _errorMessage;

  List<JoinRequest> _joinRequests = [];

  String _selectedFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadJoinRequests();
  }

  Future<void> _loadJoinRequests() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final requests =
          await JoinRequestService.getProjectJoinRequests(
        projectId: widget.projectId,
      );

      if (!mounted) return;

      setState(() {
        _joinRequests = requests;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage =
            error.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  List<JoinRequest> get _filteredRequests {
    if (_selectedFilter == 'ALL') {
      return _joinRequests;
    }

    return _joinRequests
        .where((request) => request.status == _selectedFilter)
        .toList();
  }

  int _countRequests(String status) {
    if (status == 'ALL') {
      return _joinRequests.length;
    }

    return _joinRequests
        .where((request) => request.status == status)
        .length;
  }

  Future<void> _updateRequest(
    JoinRequest request,
    String status,
  ) async {
    final action = status == 'ACCEPTED' ? 'accept' : 'reject';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            status == 'ACCEPTED'
                ? 'Accept Request?'
                : 'Reject Request?',
          ),
          content: Text(
            'Are you sure you want to $action '
            'the request from ${request.user.fullName}?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: status == 'ACCEPTED'
                    ? Colors.green
                    : Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              child: Text(
                status == 'ACCEPTED' ? 'Accept' : 'Reject',
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await JoinRequestService.updateJoinRequest(
        projectId: widget.projectId,
        requestId: request.id,
        status: status,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'ACCEPTED'
                ? 'Join request accepted successfully!'
                : 'Join request rejected successfully!',
          ),
          backgroundColor: status == 'ACCEPTED'
              ? Colors.green
              : Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );

      await _loadJoinRequests();
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _formatDate(DateTime date) {
    final localDate = date.toLocal();

    return '${localDate.day.toString().padLeft(2, '0')}/'
        '${localDate.month.toString().padLeft(2, '0')}/'
        '${localDate.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text(
          'Join Requests',
          style: TextStyle(
            color: _textColor,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          _buildProjectHeader(),
          _buildSummary(),
          _buildFilters(),
          Expanded(
            child: _buildRequestList(),
          ),
        ],
      ),
    );
  }

  Widget _buildProjectHeader() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.projectTitle,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: _textColor,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Manage people who want to join your project.',
            style: TextStyle(
              fontSize: 13,
              color: _mutedColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: _SummaryCard(
              title: 'All',
              count: _countRequests('ALL'),
              color: _primaryColor,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _SummaryCard(
              title: 'Pending',
              count: _countRequests('PENDING'),
              color: Colors.orange,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _SummaryCard(
              title: 'Accepted',
              count: _countRequests('ACCEPTED'),
              color: Colors.green,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    final filters = [
      'ALL',
      'PENDING',
      'ACCEPTED',
      'REJECTED',
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: filters.map((filter) {
          final bool isSelected = _selectedFilter == filter;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                filter == 'ALL'
                    ? 'All'
                    : _formatStatus(filter),
              ),
              selected: isSelected,
              selectedColor: _primaryColor.withValues(alpha: 0.12),
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: isSelected ? _primaryColor : _mutedColor,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
              side: BorderSide(
                color: isSelected
                    ? _primaryColor
                    : const Color(0xFFE9ECF2),
              ),
              onSelected: (_) {
                setState(() {
                  _selectedFilter = filter;
                });
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRequestList() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: _primaryColor,
        ),
      );
    }

    if (_errorMessage != null) {
      return _buildErrorState();
    }

    final requests = _filteredRequests;

    if (requests.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      onRefresh: _loadJoinRequests,
      color: _primaryColor,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: requests.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (context, index) {
          return _JoinRequestCard(
            request: requests[index],
            formatDate: _formatDate,
            onAccept: () {
              _updateRequest(requests[index], 'ACCEPTED');
            },
            onReject: () {
              _updateRequest(requests[index], 'REJECTED');
            },
          );
        },
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 48,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _mutedColor,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadJoinRequests,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final message = _selectedFilter == 'ALL'
        ? 'No one has requested to join this project yet.'
        : 'No ${_selectedFilter.toLowerCase()} requests found.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.group_outlined,
              size: 58,
              color: Color(0xFF9AA3B2),
            ),
            const SizedBox(height: 14),
            const Text(
              'No Join Requests',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: _textColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: _mutedColor,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatStatus(String status) {
    return status[0] + status.substring(1).toLowerCase();
  }
}

// Summary card.
class _SummaryCard extends StatelessWidget {
  final String title;
  final int count;
  final Color color;

  const _SummaryCard({
    required this.title,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFE9ECF2),
        ),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF687386),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// Individual join request card.
class _JoinRequestCard extends StatelessWidget {
  final JoinRequest request;
  final String Function(DateTime) formatDate;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _JoinRequestCard({
    required this.request,
    required this.formatDate,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final bool isPending = request.status == 'PENDING';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFE9ECF2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 23,
                backgroundColor: const Color(0xFFEAF0FF),
                child: Text(
                  request.user.fullName.isNotEmpty
                      ? request.user.fullName[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: Color(0xFF3157D5),
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.user.fullName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF172033),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '@${request.user.username}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF687386),
                      ),
                    ),
                    if (request.user.email != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        request.user.email!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF687386),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _RequestStatusBadge(status: request.status),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Application Message',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172033),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            request.message?.isNotEmpty == true
                ? request.message!
                : 'No message provided.',
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: Color(0xFF687386),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 14,
                color: Color(0xFF687386),
              ),
              const SizedBox(width: 6),
              Text(
                'Applied on ${formatDate(request.createdAt)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF687386),
                ),
              ),
            ],
          ),
          if (isPending) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onReject,
                    icon: const Icon(
                      Icons.close,
                      size: 17,
                    ),
                    label: const Text('Reject'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(
                        color: Colors.redAccent,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onAccept,
                    icon: const Icon(
                      Icons.check,
                      size: 17,
                    ),
                    label: const Text('Accept'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// Request status badge.
class _RequestStatusBadge extends StatelessWidget {
  final String status;

  const _RequestStatusBadge({
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    final Color color;
    final Color backgroundColor;

    switch (status) {
      case 'ACCEPTED':
        color = Colors.green.shade700;
        backgroundColor = const Color(0xFFEAF7EF);
        break;
      case 'REJECTED':
        color = Colors.red.shade700;
        backgroundColor = const Color(0xFFFFEEEE);
        break;
      default:
        color = Colors.orange.shade800;
        backgroundColor = const Color(0xFFFFF4E5);
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}
