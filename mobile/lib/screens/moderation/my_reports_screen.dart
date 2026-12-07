import 'package:flutter/material.dart';

import '../../services/moderation_service.dart';

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  final List<Map<String, dynamic>> _reports = [];

  static const int _limit = 20;

  int _page = 1;
  int _requestVersion = 0;

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasNextPage = false;

  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports({bool loadMore = false}) async {
    if (loadMore && (_loading || _loadingMore || !_hasNextPage)) {
      return;
    }

    final version = ++_requestVersion;
    final requestedPage = loadMore ? _page + 1 : 1;

    setState(() {
      _loading = !loadMore;
      _loadingMore = loadMore;
      _error = null;
    });

    try {
      final data = await ModerationService.getMyReports(
        page: requestedPage,
        limit: _limit,
        status: _status,
      );

      final rawReports = data['reports'] as List;

      final reports = rawReports
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      final pagination = Map<String, dynamic>.from(data['pagination'] as Map);

      if (!mounted || version != _requestVersion) return;

      setState(() {
        if (!loadMore) {
          _reports.clear();
        }

        _reports.addAll(reports);
        _page = requestedPage;
        _hasNextPage = pagination['hasNextPage'] == true;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || version != _requestVersion) return;

      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');

    if (date == null) return 'Unknown date';

    final local = date.toLocal();

    return MaterialLocalizations.of(context).formatMediumDate(local);
  }

  Color _statusColor(String status) {
    final colors = Theme.of(context).colorScheme;

    switch (status) {
      case 'PENDING':
        return Colors.orange.shade800;
      case 'UNDER_REVIEW':
        return colors.primary;
      case 'RESOLVED':
        return Colors.green.shade700;
      case 'DISMISSED':
        return colors.onSurfaceVariant;
      default:
        return colors.onSurfaceVariant;
    }
  }

  String _statusLabel(String status) {
    return ModerationService.reportStatuses[status] ?? status;
  }

  Future<void> _showReportDetails(Map<String, dynamic> report) async {
    final status = report['status']?.toString() ?? 'PENDING';

    final reason = report['reason']?.toString() ?? '';

    final description = report['description']?.toString().trim() ?? '';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Report details'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _detail(
                  'Reported item',
                  report['targetLabel']?.toString() ?? 'Unavailable',
                ),
                _detail(
                  'Target type',
                  report['targetType'] == 'PROJECT' ? 'Project' : 'User',
                ),
                _detail(
                  'Reason',
                  ModerationService.reportReasons[reason] ?? reason,
                ),
                _detail('Status', _statusLabel(status)),
                _detail('Submitted', _formatDate(report['createdAt'])),
                if (report['reviewedAt'] != null)
                  _detail('Reviewed', _formatDate(report['reviewedAt'])),
                if (report['resolvedAt'] != null)
                  _detail('Finalized', _formatDate(report['resolvedAt'])),
                _detail(
                  'Description',
                  description.isEmpty
                      ? 'No additional description'
                      : description,
                ),
                _detail('Report ID', report['id']?.toString() ?? ''),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          SelectableText(value),
        ],
      ),
    );
  }

  Widget _reportCard(Map<String, dynamic> report) {
    final status = report['status']?.toString() ?? 'PENDING';

    final reason = report['reason']?.toString() ?? '';

    final isProject = report['targetType'] == 'PROJECT';

    final statusColor = _statusColor(status);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showReportDetails(report),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    child: Icon(
                      isProject ? Icons.work_outline : Icons.person_outline,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          report['targetLabel']?.toString() ?? 'Unavailable',
                          style: Theme.of(context).textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isProject ? 'Project report' : 'User report',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 16),
              Text(ModerationService.reportReasons[reason] ?? reason),
              const SizedBox(height: 12),
              Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _statusLabel(status),
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _formatDate(report['createdAt']),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () => _loadReports(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                children: [
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _loadReports(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          if (_reports.isEmpty && _error == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 80),
              child: Column(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 64,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No reports found',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _status == null
                        ? 'Your submitted reports will appear here.'
                        : 'No reports match the selected status.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ..._reports.map(_reportCard),
          if (_loadingMore)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_hasNextPage)
            OutlinedButton(
              onPressed: () => _loadReports(loadMore: true),
              child: const Text('Load more reports'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My reports'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : () => _loadReports(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: DropdownButtonFormField<String>(
              initialValue: _status ?? 'ALL',
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Report status',
                prefixIcon: Icon(Icons.filter_list),
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(
                  value: 'ALL',
                  child: Text('All reports'),
                ),
                ...ModerationService.reportStatuses.entries.map(
                  (entry) => DropdownMenuItem(
                    value: entry.key,
                    child: Text(entry.value),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _status = value == 'ALL' ? null : value;
                  _reports.clear();
                  _hasNextPage = false;
                });

                _loadReports();
              },
            ),
          ),
          Expanded(child: _buildContent()),
        ],
      ),
    );
  }
}
