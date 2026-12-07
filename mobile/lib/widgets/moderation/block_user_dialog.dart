import 'package:flutter/material.dart';

import '../../services/moderation_service.dart';

class BlockUserDialog extends StatefulWidget {
  final String userId;
  final String userName;
  final bool blockedByMe;

  const BlockUserDialog({
    super.key,
    required this.userId,
    required this.userName,
    required this.blockedByMe,
  });

  static Future<bool> show(
    BuildContext context, {
    required String userId,
    required String userName,
    required bool blockedByMe,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BlockUserDialog(
        userId: userId,
        userName: userName,
        blockedByMe: blockedByMe,
      ),
    );

    if (result == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            blockedByMe
                ? '$userName has been unblocked.'
                : '$userName has been blocked.',
          ),
        ),
      );
    }

    return result == true;
  }

  @override
  State<BlockUserDialog> createState() => _BlockUserDialogState();
}

class _BlockUserDialogState extends State<BlockUserDialog> {
  bool _submitting = false;
  String? _error;

  Future<void> _submit() async {
    if (_submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      if (widget.blockedByMe) {
        await ModerationService.unblockUser(userId: widget.userId);
      } else {
        await ModerationService.blockUser(userId: widget.userId);
      }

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
    final unblocking = widget.blockedByMe;
    final colors = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        icon: Icon(
          unblocking ? Icons.person_add_alt_1_outlined : Icons.block,
          color: unblocking ? colors.primary : colors.error,
        ),
        title: Text(
          unblocking
              ? 'Unblock ${widget.userName}?'
              : 'Block ${widget.userName}?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              unblocking
                  ? 'This will remove your block on this user. '
                        'Messaging can resume if no other restriction '
                        'is active.'
                  : 'You and this user will no longer be able '
                        'to send private messages to each other. '
                        'You can unblock this user later.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: TextStyle(color: colors.error)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: unblocking
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onError,
                  ),
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(unblocking ? 'Unblock' : 'Block'),
          ),
        ],
      ),
    );
  }
}
