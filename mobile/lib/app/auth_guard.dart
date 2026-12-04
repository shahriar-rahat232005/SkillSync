import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/email_verification_screen.dart';
import '../screens/login_screen.dart';
import '../services/api_service.dart';

class AuthGuard extends StatefulWidget {
  final Widget child;

  const AuthGuard({
    super.key,
    required this.child,
  });

  @override
  State<AuthGuard> createState() => _AuthGuardState();
}

class _AuthGuardState extends State<AuthGuard> {
  late Future<Map<String, dynamic>?> _verification;

  Timer? _retryTimer;
  DateTime? _retryAvailableAt;

  int _retrySeconds = 0;

  @override
  void initState() {
    super.initState();

    _verification = _restoreSession();
  }

  // Restore the session and handle structured API errors.
  Future<Map<String, dynamic>?> _restoreSession() async {
    try {
      return await ApiService.restoreSession();
    } on ApiException catch (error) {
      if (mounted && error.statusCode == 429) {
        final retryAfter = error.retryAfterSeconds;

        if (retryAfter != null && retryAfter > 0) {
          _startRetryCooldown(retryAfter);
        }
      }

      rethrow;
    }
  }

  // Start a countdown when the backend limits requests.
  void _startRetryCooldown(int seconds) {
    _retryTimer?.cancel();

    _retryAvailableAt = DateTime.now().add(
      Duration(seconds: seconds),
    );

    setState(() {
      _retrySeconds = seconds;
    });

    _retryTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        final remainingMilliseconds = _retryAvailableAt!
            .difference(DateTime.now())
            .inMilliseconds;

        final remainingSeconds = remainingMilliseconds > 0
            ? (remainingMilliseconds / 1000).ceil()
            : 0;

        setState(() {
          _retrySeconds = remainingSeconds;
        });

        if (remainingSeconds == 0) {
          timer.cancel();
          _retryTimer = null;
          _retryAvailableAt = null;
        }
      },
    );
  }

  // Retry session verification after a temporary failure.
  void _retryVerification() {
    if (_retrySeconds > 0) {
      return;
    }

    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAvailableAt = null;

    setState(() {
      _verification = _restoreSession();
    });
  }

  // Select an appropriate error title.
  String _getErrorTitle(Object? error) {
    if (error is ApiException) {
      if (error.statusCode == 429) {
        return 'Too many requests';
      }

      final statusCode = error.statusCode;

      if (statusCode != null && statusCode >= 500) {
        return 'Server temporarily unavailable';
      }
    }

    return 'Unable to verify your session';
  }

  // Select an appropriate error message.
  String _getErrorMessage(Object? error) {
    if (error is ApiException) {
      return error.message;
    }

    return 'Unable to verify your session. '
        'Please check your connection and try again.';
  }

  // Select an appropriate error icon.
  IconData _getErrorIcon(Object? error) {
    if (error is ApiException &&
        error.statusCode == 429) {
      return Icons.timer_outlined;
    }

    return Icons.cloud_off_rounded;
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _verification,
      builder: (context, snapshot) {
        // Display a loading indicator during session verification.
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        // Handle network, server and rate-limit errors.
        if (snapshot.hasError) {
          final error = snapshot.error;

          return Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _getErrorIcon(error),
                        size: 64,
                        color: const Color(0xFF687386),
                      ),
                      const SizedBox(height: 20),

                      Text(
                        _getErrorTitle(error),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172033),
                        ),
                      ),
                      const SizedBox(height: 12),

                      Text(
                        _getErrorMessage(error),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF687386),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 24),

                      FilledButton(
                        onPressed: _retrySeconds > 0
                            ? null
                            : _retryVerification,
                        child: Text(
                          _retrySeconds > 0
                              ? 'Try Again in ${_retrySeconds}s'
                              : 'Try Again',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final user = snapshot.data;

        // No valid session exists.
        if (user == null) {
          return const LoginScreen();
        }

        // Retrieve the latest email verification information.
        final email = user['email'] as String;
        final isEmailVerified =
            user['isEmailVerified'] as bool;

        // Prevent unverified users from accessing protected screens.
        if (!isEmailVerified) {
          return EmailVerificationScreen(
            email: email,
          );
        }

        // Allow verified users to access the requested screen.
        return widget.child;
      },
    );
  }
}