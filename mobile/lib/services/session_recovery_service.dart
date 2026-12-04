
import 'package:flutter/material.dart';

import '../app/routes.dart';
import 'api_service.dart';
import 'socket_service.dart';

enum SessionRecoveryResult {
  loginRequired,
  emailVerificationRequired,
  sessionValid,
  recoveryFailed,
}

class SessionRecoveryService {
  SessionRecoveryService._();

  // Share an ongoing recovery operation between consumers.
  static Future<SessionRecoveryResult>? _activeRecovery;

  static bool get isRecovering => _activeRecovery != null;

  // Recover the authentication session after a Socket.IO
  // authentication failure or server-side termination.
  static Future<SessionRecoveryResult> recover({
    required BuildContext context,
    required String code,
    required String message,
  }) async {
    // Reuse the existing recovery operation when multiple
    // Socket.IO consumers report session termination.
    final existingRecovery = _activeRecovery;

    if (existingRecovery != null) {
      return existingRecovery;
    }

    if (!context.mounted) {
      return SessionRecoveryResult.recoveryFailed;
    }

    // Capture the root navigator and messenger before
    // starting asynchronous authentication checks.
    final navigator = Navigator.of(
      context,
      rootNavigator: true,
    );

    final messenger = ScaffoldMessenger.maybeOf(context);

    final recovery = _recoverSession(
      navigator: navigator,
      messenger: messenger,
      code: code,
      message: message,
    );

    _activeRecovery = recovery;

    try {
      return await recovery;
    } finally {
      if (identical(_activeRecovery, recovery)) {
        _activeRecovery = null;
      }
    }
  }

  // Perform a single authentication recovery operation.
  static Future<SessionRecoveryResult> _recoverSession({
    required NavigatorState navigator,
    required ScaffoldMessengerState? messenger,
    required String code,
    required String message,
  }) async {
    try {
      // Reuse the existing authentication restoration logic.
      final user = await ApiService.restoreSession();

      if (!navigator.mounted) {
        return SessionRecoveryResult.recoveryFailed;
      }

      // No valid authentication session remains.
      if (user == null) {
        SocketService.disconnectAll();

        _showMessage(
          messenger,
          'Your session has expired. Please sign in again.',
        );

        navigator.pushNamedAndRemoveUntil(
          SkillSyncRoutes.login,
          (route) => false,
        );

        return SessionRecoveryResult.loginRequired;
      }

      final email = user['email'];
      final isEmailVerified = user['isEmailVerified'];

      // Validate the required authentication information.
      if (email is! String ||
          email.trim().isEmpty ||
          isEmailVerified is! bool) {
        throw const ApiException(
          'Invalid session user information.',
        );
      }

      // The user is authenticated but must verify their email.
      if (!isEmailVerified) {
        SocketService.disconnectAll();

        _showMessage(
          messenger,
          'Please verify your email address to continue.',
        );

        navigator.pushNamedAndRemoveUntil(
          SkillSyncRoutes.emailVerification,
          (route) => false,
          arguments: email,
        );

        return SessionRecoveryResult
            .emailVerificationRequired;
      }

      // REST authentication remains valid.
      // The consumer must decide how to recover its socket.
      debugPrint(
        'SkillSync REST session remains valid '
        'after socket termination: $code',
      );

      _showMessage(
        messenger,
        message.trim().isNotEmpty
            ? message
            : 'Your real-time connection has ended.',
      );

      return SessionRecoveryResult.sessionValid;
    } on ApiException catch (error) {
      // Preserve the stored session when recovery fails
      // because of network or server problems.
      _showMessage(
        messenger,
        error.message,
        isError: true,
      );

      return SessionRecoveryResult.recoveryFailed;
    } catch (_) {
      _showMessage(
        messenger,
        'Unable to restore your session. '
        'Please check your connection and try again.',
        isError: true,
      );

      return SessionRecoveryResult.recoveryFailed;
    }
  }

  // Display feedback only when the messenger is still active.
  static void _showMessage(
    ScaffoldMessengerState? messenger,
    String message, {
    bool isError = false,
  }) {
    if (messenger == null || !messenger.mounted) {
      return;
    }

    messenger.hideCurrentSnackBar();

    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }
}
