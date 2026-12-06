import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/conversation.dart';
import '../../models/message.dart';
import '../../services/chat_service.dart';

class UserSearchScreen extends StatefulWidget {
  const UserSearchScreen({super.key});

  @override
  State<UserSearchScreen> createState() => _UserSearchScreenState();
}

class _UserSearchScreenState extends State<UserSearchScreen> {
  static const Color _primary = Color(0xFF3157D5);
  static const Color _background = Color(0xFFF7F8FC);
  static const Color _text = Color(0xFF172033);
  static const Color _muted = Color(0xFF687386);

  final TextEditingController _searchController = TextEditingController();

  Timer? _debounce;

  List<ChatUser> _users = [];

  bool _isLoading = false;
  bool _isCreating = false;
  bool _hasSearched = false;

  String? _error;
  String? _creatingUserId;

  int _page = 1;
  int _searchVersion = 0;

  bool _hasNextPage = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();

    final version = ++_searchVersion;
    final query = value.trim();

    setState(() {
      _users = [];
      _error = null;
      _page = 1;
      _hasNextPage = false;
      _hasSearched = false;
      _isLoading = query.isNotEmpty;
    });

    if (query.isEmpty) return;

    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => _searchUsers(query: query, version: version, page: 1),
    );
  }

  Future<void> _searchUsers({
    required String query,
    required int version,
    required int page,
  }) async {
    if (!mounted || version != _searchVersion) {
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final result = await ChatService.searchUsers(
        search: query,
        page: page,
        limit: 20,
      );

      if (!mounted || version != _searchVersion) {
        return;
      }

      setState(() {
        if (page == 1) {
          _users = result.users;
        } else {
          final existingIds = _users.map((user) => user.id).toSet();

          _users.addAll(result.users.where((user) => existingIds.add(user.id)));
        }

        _page = result.pagination.currentPage;
        _hasNextPage = result.pagination.hasNextPage;
        _hasSearched = true;
      });
    } catch (error) {
      if (!mounted || version != _searchVersion) {
        return;
      }

      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _hasSearched = true;
      });
    } finally {
      if (mounted && version == _searchVersion) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || !_hasNextPage) return;

    await _searchUsers(
      query: _searchController.text.trim(),
      version: _searchVersion,
      page: _page + 1,
    );
  }

  Future<void> _startConversation(ChatUser user) async {
    if (_isCreating) return;

    setState(() {
      _isCreating = true;
      _creatingUserId = user.id;
    });

    try {
      final conversation = await ChatService.createConversation(
        recipientId: user.id,
      );

      if (!mounted) return;

      Navigator.pop<Conversation>(context, conversation);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCreating = false;
          _creatingUserId = null;
        });
      }
    }
  }

  String _initial(String name) {
    final value = name.trim();

    return value.isEmpty ? '?' : value.characters.first.toUpperCase();
  }

  Widget _buildUser(ChatUser user) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE9ECF2)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          radius: 25,
          backgroundColor: const Color(0xFFE8EDFF),
          child: Text(
            _initial(user.fullName),
            style: const TextStyle(
              color: _primary,
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
        ),
        title: Text(
          user.fullName,
          style: const TextStyle(color: _text, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '@${user.username}',
          style: const TextStyle(color: _muted),
        ),
        trailing: _creatingUserId == user.id
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.chat_bubble_outline, color: _primary),
        enabled: !_isCreating,
        onTap: () => _startConversation(user),
      ),
    );
  }

  Widget _buildEmptyState(IconData icon, String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: _muted),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _text,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResults() {
    if (_isLoading && _users.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _users.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _onSearchChanged(_searchController.text),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (!_hasSearched) {
      return _buildEmptyState(
        Icons.person_search_outlined,
        'Find people',
        'Search by full name or username '
            'to start a conversation.',
      );
    }

    if (_users.isEmpty) {
      return _buildEmptyState(
        Icons.search_off,
        'No users found',
        'Try a different name or username.',
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        ..._users.map(_buildUser),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        if (_isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_hasNextPage)
          OutlinedButton(onPressed: _loadMore, child: const Text('Load more')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _text,
        title: const Text('New Conversation'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              autofocus: true,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search name or username',
                counterText: '',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _searchController.clear();
                    _onSearchChanged('');
                  },
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(child: _buildResults()),
        ],
      ),
    );
  }
}
