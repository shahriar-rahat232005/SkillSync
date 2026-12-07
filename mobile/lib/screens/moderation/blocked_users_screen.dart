import 'package:flutter/material.dart';

import '../../services/moderation_service.dart';
import '../../widgets/moderation/block_user_dialog.dart';

class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final List<Map<String, dynamic>> _blocks = [];

  static const int _limit = 20;

  int _page = 1;
  int _requestVersion = 0;

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasNextPage = false;
  bool _changingBlock = false;

  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBlockedUsers();
  }

  Future<void> _loadBlockedUsers({bool loadMore = false}) async {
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
      final data = await ModerationService.getBlockedUsers(
        page: requestedPage,
        limit: _limit,
      );

      final rawBlocks = data['blocks'] as List;

      final blocks = rawBlocks
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      final pagination = Map<String, dynamic>.from(data['pagination'] as Map);

      if (!mounted || version != _requestVersion) {
        return;
      }

      setState(() {
        if (!loadMore) {
          _blocks.clear();
        }

        _blocks.addAll(blocks);
        _page = requestedPage;
        _hasNextPage = pagination['hasNextPage'] == true;

        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || version != _requestVersion) {
        return;
      }

      setState(() {
        _loading = false;
        _loadingMore = false;

        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _unblockUser({
    required String userId,
    required String userName,
  }) async {
    if (_changingBlock) return;

    setState(() => _changingBlock = true);

    try {
      final changed = await BlockUserDialog.show(
        context,
        userId: userId,
        userName: userName,
        blockedByMe: true,
      );

      if (!mounted) return;

      if (changed) {
        setState(() {
          _blocks.removeWhere((block) => block['blockedUserId'] == userId);
        });

        await _loadBlockedUsers();
      }
    } finally {
      if (mounted) {
        setState(() => _changingBlock = false);
      }
    }
  }

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');

    if (date == null) return 'Unknown date';

    return MaterialLocalizations.of(context).formatMediumDate(date.toLocal());
  }

  Widget _avatar({required String name, required String? imageUrl}) {
    final fallback = CircleAvatar(
      radius: 26,
      child: Text(
        name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase(),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );

    if (imageUrl == null || imageUrl.trim().isEmpty) {
      return fallback;
    }

    return ClipOval(
      child: Image.network(
        imageUrl,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (context, child, progress) {
          return progress == null ? child : fallback;
        },
      ),
    );
  }

  Widget _userCard(Map<String, dynamic> block) {
    final rawUser = block['blockedUser'];

    final user = rawUser is Map
        ? Map<String, dynamic>.from(rawUser)
        : <String, dynamic>{};

    final userId = (block['blockedUserId'] ?? user['id'] ?? '').toString();

    final fullName = user['fullName']?.toString() ?? 'Unavailable user';

    final username = user['username']?.toString() ?? '';

    final imageUrl = user['profileImageUrl']?.toString();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _avatar(name: fullName, imageUrl: imageUrl),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fullName,
                        style: Theme.of(context).textTheme.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (username.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '@$username',
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Blocked on ${_formatDate(block['createdAt'])}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: _changingBlock || userId.isEmpty
                    ? null
                    : () => _unblockUser(userId: userId, userName: fullName),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: const Text('Unblock'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () => _loadBlockedUsers(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Blocked users cannot exchange private '
                    'messages with you. Existing conversations '
                    'and message history are preserved.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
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
                    onPressed: () => _loadBlockedUsers(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          if (_blocks.isEmpty && _error == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 70),
              child: Column(
                children: [
                  Icon(
                    Icons.people_outline,
                    size: 64,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No blocked users',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Users you block will appear here.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ..._blocks.map(_userCard),
          if (_loadingMore)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_hasNextPage)
            OutlinedButton(
              onPressed: _changingBlock
                  ? null
                  : () => _loadBlockedUsers(loadMore: true),
              child: const Text('Load more users'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Blocked users'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading || _changingBlock
                ? null
                : () => _loadBlockedUsers(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _buildContent(),
    );
  }
}
