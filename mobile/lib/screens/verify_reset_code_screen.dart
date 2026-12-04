
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import 'reset_password_screen.dart';

class VerifyResetCodeScreen extends StatefulWidget {
  final String email;

  const VerifyResetCodeScreen({
    super.key,
    required this.email,
  });

  @override
  State<VerifyResetCodeScreen> createState() =>
      _VerifyResetCodeScreenState();
}

class _VerifyResetCodeScreenState
    extends State<VerifyResetCodeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  bool _isLoading = false;
  bool _isResending = false;
  bool _requiresNewCode = false;

  int? _remainingAttempts;

  String? _errorMessage;
  String? _successMessage;

  Timer? _cooldownTimer;

  DateTime? _resendAvailableAt;
  DateTime? _verifyAvailableAt;

  int _resendSeconds = 0;
  int _verifySeconds = 0;

  bool get _isBusy => _isLoading || _isResending;

  bool get _isResendLimited =>
      _resendAvailableAt != null &&
      DateTime.now().isBefore(_resendAvailableAt!);

  bool get _isVerifyLimited =>
      _verifyAvailableAt != null &&
      DateTime.now().isBefore(_verifyAvailableAt!);

  @override
  void initState() {
    super.initState();

    // A reset-code request was made before opening this screen.
    _resendAvailableAt = DateTime.now().add(
      const Duration(seconds: 60),
    );

    _resendSeconds = 60;

    _ensureCooldownTimer();
  }

  // Calculate the remaining time from a cooldown deadline.
  int _remainingSeconds(DateTime? deadline) {
    if (deadline == null) return 0;

    final milliseconds =
        deadline.difference(DateTime.now()).inMilliseconds;

    return milliseconds > 0
        ? (milliseconds / 1000).ceil()
        : 0;
  }

  // Maintain independent resend and verification countdowns.
  void _ensureCooldownTimer() {
    if (_cooldownTimer?.isActive == true) return;

    _cooldownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        final resendSeconds =
            _remainingSeconds(_resendAvailableAt);

        final verifySeconds =
            _remainingSeconds(_verifyAvailableAt);

        setState(() {
          _resendSeconds = resendSeconds;
          _verifySeconds = verifySeconds;

          if (resendSeconds == 0) {
            _resendAvailableAt = null;
          }

          if (verifySeconds == 0) {
            _verifyAvailableAt = null;
          }
        });

        if (resendSeconds == 0 && verifySeconds == 0) {
          timer.cancel();
          _cooldownTimer = null;
        }
      },
    );
  }

  // Start or extend the resend cooldown.
  void _startResendCooldown(int seconds) {
    if (!mounted || seconds <= 0) return;

    final deadline = DateTime.now().add(
      Duration(seconds: seconds),
    );

    setState(() {
      if (_resendAvailableAt == null ||
          deadline.isAfter(_resendAvailableAt!)) {
        _resendAvailableAt = deadline;
      }

      _resendSeconds =
          _remainingSeconds(_resendAvailableAt);
    });

    _ensureCooldownTimer();
  }

  // Start or extend the verification cooldown.
  void _startVerifyCooldown(int seconds) {
    if (!mounted || seconds <= 0) return;

    final deadline = DateTime.now().add(
      Duration(seconds: seconds),
    );

    setState(() {
      if (_verifyAvailableAt == null ||
          deadline.isAfter(_verifyAvailableAt!)) {
        _verifyAvailableAt = deadline;
      }

      _verifySeconds =
          _remainingSeconds(_verifyAvailableAt);
    });

    _ensureCooldownTimer();
  }

  // Format a cooldown duration.
  String _formatRetryTime(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;

    if (minutes == 0) {
      return '${remainingSeconds}s';
    }

    return '${minutes}m ${remainingSeconds}s';
  }

  // Display an error without exposing internal exception details.
  void _showError(String message) {
    if (!mounted) return;

    setState(() {
      _errorMessage = message;
      _successMessage = null;
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  // Request another password-reset code.
  Future<void> _resendCode() async {
    if (_isBusy || _isResendLimited) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _isResending = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      await ApiService.requestPasswordReset(
        email: widget.email,
      );

      if (!mounted) return;

      _codeController.clear();

      setState(() {
        _remainingAttempts = null;
        _requiresNewCode = false;

        // Preserve the backend's generic recovery response.
        _successMessage =
            'If an account exists with this email, '
            'a password-reset code will be sent.';
      });

      _startResendCooldown(60);
    } on ApiException catch (error) {
      if (!mounted) return;

      if (error.statusCode == 429) {
        final retryAfter = error.retryAfterSeconds;

        if (retryAfter != null && retryAfter > 0) {
          _startResendCooldown(retryAfter);
        }
      }

      _showError(error.message);
    } catch (_) {
      if (!mounted) return;

      _showError(
        'Unable to request another reset code. '
        'Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isResending = false;
        });
      }
    }
  }

  // Verify the six-digit password-reset code.
  Future<void> _verifyCode() async {
    if (_isBusy ||
        _isVerifyLimited ||
        _requiresNewCode) {
      return;
    }

    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    final code = _codeController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      await ApiService.verifyPasswordResetCode(
        email: widget.email,
        resetCode: code,
      );

      if (!mounted) return;

      setState(() {
        _remainingAttempts = null;
      });

      // The backend will validate the code again when
      // the user submits a new password.
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ResetPasswordScreen(
            email: widget.email,
            resetCode: code,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;

      if (error.statusCode == 429) {
        final retryAfter = error.retryAfterSeconds;

        if (retryAfter != null && retryAfter > 0) {
          _startVerifyCooldown(retryAfter);
        }
      }

      final remainingAttempts = error.remainingAttempts;

      final message = error.message.toLowerCase();

      final requiresNewCode =
          error.statusCode == 400 &&
          (remainingAttempts == 0 ||
              message.contains('invalid or expired') ||
              message.contains('too many incorrect attempts'));

      setState(() {
        if (remainingAttempts != null) {
          _remainingAttempts = remainingAttempts;
        }

        if (requiresNewCode) {
          _requiresNewCode = true;
        }

        _errorMessage = error.message;
        _successMessage = null;
      });

      if (requiresNewCode) {
        _codeController.clear();
      }
    } catch (_) {
      if (!mounted) return;

      _showError(
        'Unable to verify the reset code. '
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

  // Display error, success or cooldown information.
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
    return PopScope(
      canPop: !_isBusy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Verify Reset Code'),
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
                        Icons.mark_email_read_outlined,
                        size: 76,
                        color: Color(0xFF3157D5),
                      ),
                      const SizedBox(height: 24),

                      Text(
                        'Check your email',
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
                        'If an account exists, enter the '
                        'six-digit reset code sent to '
                        '${widget.email}.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(
                              color: Colors.grey.shade600,
                            ),
                      ),
                      const SizedBox(height: 32),

                      // Six-digit OTP input.
                      TextFormField(
                        controller: _codeController,
                        enabled: !_isBusy &&
                            !_requiresNewCode,
                        keyboardType: TextInputType.number,
                        autofillHints: const [
                          AutofillHints.oneTimeCode,
                        ],
                        inputFormatters: [
                          FilteringTextInputFormatter
                              .digitsOnly,
                        ],
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          letterSpacing: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Six-digit reset code',
                          hintText: '000000',
                          prefixIcon: Icon(
                            Icons.lock_outline,
                          ),
                          border: OutlineInputBorder(),
                          counterText: '',
                        ),
                        validator: (value) {
                          if (value == null ||
                              !RegExp(r'^[0-9]{6}$')
                                  .hasMatch(value.trim())) {
                            return 'Enter a valid six-digit code';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      // Display verification or resend errors.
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

                      // Display successful resend feedback.
                      if (_successMessage != null) ...[
                        _buildFeedback(
                          message: _successMessage!,
                          icon: Icons.info_outline_rounded,
                          backgroundColor:
                              const Color(0xFFEFF6FF),
                          borderColor:
                              const Color(0xFFBFDBFE),
                          textColor:
                              const Color(0xFF1D4ED8),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Display remaining incorrect attempts.
                      if (_remainingAttempts != null &&
                          !_requiresNewCode) ...[
                        Text(
                          'Remaining attempts: '
                          '$_remainingAttempts',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFB45309),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Require a new code after expiration
                      // or maximum incorrect attempts.
                      if (_requiresNewCode) ...[
                        _buildFeedback(
                          message:
                              'Please request a new reset '
                              'code before continuing.',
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

                      // Verification rate-limit countdown.
                      if (_verifySeconds > 0) ...[
                        _buildFeedback(
                          message:
                              'Verification is temporarily '
                              'restricted. Try again in '
                              '${_formatRetryTime(_verifySeconds)}.',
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

                      // Verify reset code button.
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: _isBusy ||
                                  _isVerifyLimited ||
                                  _requiresNewCode
                              ? null
                              : _verifyCode,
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
                                  _verifySeconds > 0
                                      ? 'Try again in '
                                          '${_formatRetryTime(_verifySeconds)}'
                                      : 'Verify Code',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      const Text(
                        "Didn't receive the code?",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF687386),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Resend reset code button.
                      TextButton(
                        onPressed: _isBusy ||
                                _isResendLimited
                            ? null
                            : _resendCode,
                        child: _isResending
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child:
                                    CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _resendSeconds > 0
                                    ? 'Resend code in '
                                        '${_formatRetryTime(_resendSeconds)}'
                                    : 'Resend Reset Code',
                              ),
                      ),
                      const SizedBox(height: 8),

                      const Text(
                        'Check your spam or junk folder '
                        'if you cannot find the email.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF687386),
                          height: 1.5,
                        ),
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
