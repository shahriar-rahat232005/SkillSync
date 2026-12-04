
import 'dart:async';

import 'package:flutter/material.dart';

import '../core/utils/validators.dart';
import '../services/api_service.dart';
import '../widgets/forms/app_text_field.dart';
import 'verify_reset_code_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState
    extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  bool _isLoading = false;

  Timer? _retryTimer;
  DateTime? _retryAvailableAt;

  int _retrySeconds = 0;

  // Determine whether password-reset requests are restricted.
  bool get _isRateLimited =>
      _retryAvailableAt != null &&
      DateTime.now().isBefore(_retryAvailableAt!);

  // Start a cooldown using the backend retry duration.
  void _startRetryCooldown(int seconds) {
    if (!mounted || seconds <= 0) return;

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

  // Format the remaining cooldown duration.
  String _formatRetryTime(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;

    if (minutes == 0) {
      return '${remainingSeconds}s';
    }

    return '${minutes}m ${remainingSeconds}s';
  }

  // Display a user-friendly message.
  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  // Request a password-reset code.
  Future<void> _sendResetCode() async {
    // Prevent duplicate or rate-limited submissions.
    if (_isLoading || _isRateLimited) return;

    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final email =
        _emailController.text.trim().toLowerCase();

    setState(() {
      _isLoading = true;
    });

    try {
      await ApiService.requestPasswordReset(
        email: email,
      );

      if (!mounted) return;

      // Apply the same local resend cooldown to all
      // successful request responses.
      _startRetryCooldown(60);

      // Preserve the generic response to avoid revealing
      // whether an account exists.
      _showMessage(
        'If an account exists with this email, '
        'a password-reset code will be sent.',
      );

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VerifyResetCodeScreen(
            email: email,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;

      // Respect backend rate-limit responses.
      if (error.statusCode == 429) {
        final retryAfter = error.retryAfterSeconds;

        if (retryAfter != null && retryAfter > 0) {
          _startRetryCooldown(retryAfter);
        }
      }

      _showMessage(error.message);
    } catch (error) {
      if (!mounted) return;

      _showMessage(
        error.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isLoading,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Forgot Password'),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 460,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.lock_reset_rounded,
                        size: 76,
                        color: Color(0xFF3157D5),
                      ),
                      const SizedBox(height: 24),

                      Text(
                        'Forgot your password?',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 12),

                      Text(
                        'Enter the email address associated with '
                        'your account. If an account exists, '
                        'we will send you a six-digit '
                        'password reset code.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(
                              color: Colors.grey.shade600,
                            ),
                      ),
                      const SizedBox(height: 32),

                      AppTextField(
                        controller: _emailController,
                        label: 'Email address',
                        hint: 'Enter your registered email',
                        keyboardType:
                            TextInputType.emailAddress,
                        prefixIcon: Icons.email_outlined,
                        validator: AppValidators.email,
                        enabled: !_isLoading,
                      ),
                      const SizedBox(height: 24),

                      // Display the remaining request cooldown.
                      if (_retrySeconds > 0) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7ED),
                            borderRadius:
                                BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFFED7AA),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.timer_outlined,
                                color: Color(0xFFB45309),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'You can request another '
                                  'reset code in '
                                  '${_formatRetryTime(_retrySeconds)}.',
                                  style: const TextStyle(
                                    color: Color(0xFF92400E),
                                    fontSize: 13,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Send reset code button.
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed:
                              _isLoading || _isRateLimited
                                  ? null
                                  : _sendResetCode,
                          child: _isLoading
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child:
                                      CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _retrySeconds > 0
                                      ? 'Try again in '
                                          '${_formatRetryTime(_retrySeconds)}'
                                      : 'Send Reset Code',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Return to the login screen.
                      TextButton.icon(
                        onPressed: _isLoading
                            ? null
                            : () {
                                Navigator.pop(context);
                              },
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                        ),
                        label: const Text('Back to Login'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
