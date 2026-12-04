
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../app/routes.dart';
import '../services/api_service.dart';

class ResetPasswordScreen extends StatefulWidget {
  final String email;
  final String resetCode;

  const ResetPasswordScreen({
    super.key,
    required this.email,
    required this.resetCode,
  });

  @override
  State<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState
    extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();

  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  bool _requiresNewCode = false;
  bool _resetCompleted = false;

  String? _errorMessage;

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

  // Validate the password against backend bcrypt requirements.
  String? _validatePassword(String? value) {
    if (value == null || value.length < 8) {
      return 'Password must contain at least 8 characters';
    }

    if (utf8.encode(value).length > 72) {
      return 'Password cannot exceed 72 UTF-8 bytes';
    }

    return null;
  }

  // Display an error message.
  void _showError(String message) {
    if (!mounted) return;

    setState(() {
      _errorMessage = message;
    });
  }

  // Return to the reset-code verification screen.
  void _returnToVerification() {
    if (_isLoading || _resetCompleted) return;

    _passwordController.clear();
    _confirmPasswordController.clear();

    Navigator.pop(context);
  }

  @override
  void dispose() {
    _retryTimer?.cancel();

    _passwordController.dispose();
    _confirmPasswordController.dispose();

    super.dispose();
  }

  // Submit the new password and reset code.
  Future<void> _resetPassword() async {
    // Prevent duplicate or restricted submissions.
    if (_isLoading ||
        _isRateLimited ||
        _requiresNewCode ||
        _resetCompleted) {
      return;
    }

    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    final newPassword = _passwordController.text;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ApiService.resetPassword(
        email: widget.email,
        resetCode: widget.resetCode,
        newPassword: newPassword,
      );

      if (!mounted) return;

      // Prevent another submission after a successful reset.
      setState(() {
        _resetCompleted = true;
      });

      _passwordController.clear();
      _confirmPasswordController.clear();

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => PopScope(
          canPop: false,
          child: AlertDialog(
            icon: const Icon(
              Icons.check_circle_outline,
              color: Colors.green,
              size: 48,
            ),
            title: const Text(
              'Password Reset Successful',
            ),
            content: const Text(
              'Your password has been changed successfully. '
              'You can now log in with your new password.',
            ),
            actions: [
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: const Text('Go to Login'),
              ),
            ],
          ),
        ),
      );

      if (!mounted) return;

      // Navigate explicitly to login and remove recovery screens.
      Navigator.pushNamedAndRemoveUntil(
        context,
        SkillSyncRoutes.login,
        (route) => false,
      );
    } on ApiException catch (error) {
      if (!mounted) return;

      // Respect backend password-reset rate limits.
      if (error.statusCode == 429) {
        final retryAfter = error.retryAfterSeconds;

        if (retryAfter != null && retryAfter > 0) {
          _startRetryCooldown(retryAfter);
        }
      }

      final message = error.message.toLowerCase();

      // A previously verified OTP may have expired,
      // been replaced or exhausted its remaining attempts.
      final requiresNewCode =
          error.statusCode == 400 &&
          (error.remainingAttempts == 0 ||
              message.contains('invalid or expired') ||
              message.contains('incorrect reset code') ||
              message.contains('too many incorrect attempts'));

      setState(() {
        _errorMessage = error.message;

        if (requiresNewCode || error.statusCode == 409) {
          _requiresNewCode = true;
        }
      });

      if (_requiresNewCode) {
        _passwordController.clear();
        _confirmPasswordController.clear();
      }
    } catch (_) {
      if (!mounted) return;

      _showError(
        'Unable to reset your password. '
        'Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Build an error or cooldown feedback container.
  Widget _buildFeedback({
    required String message,
    required IconData icon,
    required Color backgroundColor,
    required Color borderColor,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: textColor,
            size: 21,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: textColor,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canEditPassword =
        !_isLoading &&
        !_requiresNewCode &&
        !_resetCompleted;

    return PopScope(
      canPop: !_isLoading && !_resetCompleted,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Reset Password'),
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
                        'Create a new password',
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
                        'Choose a strong password for '
                        'your SkillSync account.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(
                              color: Colors.grey.shade600,
                            ),
                      ),
                      const SizedBox(height: 32),

                      // New password field.
                      TextFormField(
                        controller: _passwordController,
                        enabled: canEditPassword,
                        obscureText: _obscurePassword,
                        maxLength: 72,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: 'New password',
                          prefixIcon: const Icon(
                            Icons.lock_outline,
                          ),
                          border: const OutlineInputBorder(),
                          counterText: '',
                          suffixIcon: IconButton(
                            onPressed: canEditPassword
                                ? () {
                                    setState(() {
                                      _obscurePassword =
                                          !_obscurePassword;
                                    });
                                  }
                                : null,
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: _validatePassword,
                      ),
                      const SizedBox(height: 20),

                      // Confirm new password field.
                      TextFormField(
                        controller:
                            _confirmPasswordController,
                        enabled: canEditPassword,
                        obscureText: _obscureConfirmPassword,
                        maxLength: 72,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: 'Confirm new password',
                          prefixIcon: const Icon(
                            Icons.lock_outline,
                          ),
                          border: const OutlineInputBorder(),
                          counterText: '',
                          suffixIcon: IconButton(
                            onPressed: canEditPassword
                                ? () {
                                    setState(() {
                                      _obscureConfirmPassword =
                                          !_obscureConfirmPassword;
                                    });
                                  }
                                : null,
                            icon: Icon(
                              _obscureConfirmPassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null ||
                              value.isEmpty) {
                            return 'Please confirm your password';
                          }

                          if (value !=
                              _passwordController.text) {
                            return 'Passwords do not match';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 24),

                      // Display password-reset errors.
                      if (_errorMessage != null) ...[
                        _buildFeedback(
                          message: _errorMessage!,
                          icon: Icons.error_outline_rounded,
                          backgroundColor:
                              const Color(0xFFFEF2F2),
                          borderColor:
                              const Color(0xFFFECACA),
                          textColor:
                              const Color(0xFFB91C1C),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Display reset-code recovery instructions.
                      if (_requiresNewCode) ...[
                        _buildFeedback(
                          message:
                              'Return to the verification screen '
                              'to verify a valid reset code or '
                              'request a new one.',
                          icon: Icons.refresh_rounded,
                          backgroundColor:
                              const Color(0xFFFFF7ED),
                          borderColor:
                              const Color(0xFFFED7AA),
                          textColor:
                              const Color(0xFF92400E),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Display rate-limit cooldown.
                      if (_retrySeconds > 0) ...[
                        _buildFeedback(
                          message:
                              'Password reset is temporarily '
                              'restricted. Try again in '
                              '${_formatRetryTime(_retrySeconds)}.',
                          icon: Icons.timer_outlined,
                          backgroundColor:
                              const Color(0xFFFFF7ED),
                          borderColor:
                              const Color(0xFFFED7AA),
                          textColor:
                              const Color(0xFF92400E),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Reset password button.
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: _isLoading ||
                                  _isRateLimited ||
                                  _requiresNewCode ||
                                  _resetCompleted
                              ? null
                              : _resetPassword,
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
                                      : 'Reset Password',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),

                      // Return to verification when the OTP
                      // is no longer usable.
                      if (_requiresNewCode) ...[
                        const SizedBox(height: 16),
                        TextButton.icon(
                          onPressed: _isLoading
                              ? null
                              : _returnToVerification,
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                          ),
                          label: const Text(
                            'Back to Code Verification',
                          ),
                        ),
                      ],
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
