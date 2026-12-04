import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/routes.dart';
import '../services/api_service.dart';
import '../services/secure_storage_service.dart';

class EmailVerificationScreen extends StatefulWidget {
  final String email;

  const EmailVerificationScreen({
    super.key,
    required this.email,
  });

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState
    extends State<EmailVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  Timer? _countdownTimer;

  DateTime? _resendAvailableAt;
  DateTime? _codeExpiresAt;
  DateTime? _verifyAvailableAt;

  bool _isSending = false;
  bool _isVerifying = false;
  bool _isSigningOut = false;
  bool _codeSent = false;
  bool _requiresNewCode = false;
  int? _remainingAttempts;
  int _verifySeconds = 0;

  int _resendSeconds = 0;
  int _expirySeconds = 0;

  String? _errorMessage;
  String? _successMessage;

  bool get _isBusy =>
      _isSending || _isVerifying || _isSigningOut;

  bool get _canVerify => !_isBusy && !_requiresNewCode &&
      _remainingSeconds(_verifyAvailableAt) == 0;

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  String _formatTime(int seconds) {
    final minutes = (seconds ~/ 60)
        .toString()
        .padLeft(2, '0');

    final remainingSeconds = (seconds % 60)
        .toString()
        .padLeft(2, '0');

    return '$minutes:$remainingSeconds';
  }

  String _getErrorMessage(Object error) {
    if (error is TimeoutException) {
      return 'The request timed out. Please try again.';
    }

    return error
        .toString()
        .replaceFirst('Exception: ', '');
  }

  int _remainingSeconds(DateTime? deadline) {
    if (deadline == null) return 0;

    final milliseconds = deadline
        .difference(DateTime.now())
        .inMilliseconds;

    if (milliseconds <= 0) return 0;

    return (milliseconds / 1000).ceil();
  }

  void _startCountdown({
    required int resendSeconds,
    required int expirySeconds,
  }) {
    final now = DateTime.now();

    _resendAvailableAt = now.add(
      Duration(seconds: resendSeconds),
    );

    _codeExpiresAt = now.add(
      Duration(seconds: expirySeconds),
    );

    setState(() {
      _resendSeconds = resendSeconds;
      _expirySeconds = expirySeconds;
    });

    _ensureCountdown();
  }

  void _ensureCountdown() {
    if (_countdownTimer?.isActive == true) return;

    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        setState(() {
          _resendSeconds =
              _remainingSeconds(_resendAvailableAt);

          _expirySeconds =
              _remainingSeconds(_codeExpiresAt);
          _verifySeconds = _remainingSeconds(_verifyAvailableAt);
        });

        if (_resendSeconds == 0 &&
            _expirySeconds == 0 && _verifySeconds == 0) {
          timer.cancel();
        }
      },
    );
  }

  // Recover from expired sessions and concurrent verification changes.
  Future<void> _handleApiError(ApiException error, {
    required bool sending,
  }) async {
    if (!mounted) return;

    if (error.statusCode == 401 || error.statusCode == 404 ||
        error.statusCode == 409) {
      try {
        final user = await ApiService.restoreSession();
        if (!mounted) return;
        if (user == null || user['isEmailVerified'] == true ||
            user['email'] != widget.email) {
          _countdownTimer?.cancel();
          Navigator.pushNamedAndRemoveUntil(
            context,
            user == null ? SkillSyncRoutes.login : SkillSyncRoutes.home,
            (route) => false,
          );
          return;
        }
      } catch (sessionError) {
        if (!mounted) return;
        setState(() {
          _errorMessage = _getErrorMessage(sessionError);
        });
        return;
      }
    }

    final retry = error.retryAfterSeconds;
    final message = error.message.toLowerCase();
    final needsCode = !sending && (error.remainingAttempts == 0 ||
        (error.statusCode == 400 &&
            (message.contains('no active verification code') ||
             message.contains('code has expired') ||
             message.contains('email address has changed'))));

    setState(() {
      _errorMessage = error.message;
      _successMessage = null;
      if (!sending && error.remainingAttempts != null) {
        _remainingAttempts = error.remainingAttempts;
      }
      if (needsCode) {
        _requiresNewCode = true;
        _codeExpiresAt = null;
        _expirySeconds = 0;
      }
      if (error.statusCode == 429 && retry != null && retry > 0) {
        final deadline = DateTime.now().add(Duration(seconds: retry));
        if (sending) {
          if (_resendAvailableAt == null || deadline.isAfter(_resendAvailableAt!)) {
            _resendAvailableAt = deadline;
          }
          _resendSeconds = _remainingSeconds(_resendAvailableAt);
        } else {
          if (_verifyAvailableAt == null || deadline.isAfter(_verifyAvailableAt!)) {
            _verifyAvailableAt = deadline;
          }
          _verifySeconds = _remainingSeconds(_verifyAvailableAt);
        }
      }
    });
    if (needsCode) {
      _codeController.clear();
    }
    _ensureCountdown();
  }

  Future<void> _sendCode() async {
    if (_isBusy || _remainingSeconds(_resendAvailableAt) > 0) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _isSending = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final result =
          await ApiService.requestEmailVerification();

      if (!mounted) return;

      final expiresInSeconds =
          result['expiresInSeconds'] as int;

      final resendAfterSeconds =
          result['resendAfterSeconds'] as int;

      _codeController.clear();

      setState(() {
        _codeSent = true;
        _requiresNewCode = false;
        _remainingAttempts = null;
        _successMessage =
            'Verification code sent successfully.';
      });

      _startCountdown(
        resendSeconds: resendAfterSeconds,
        expirySeconds: expiresInSeconds,
      );
    } on ApiException catch (error) {
      await _handleApiError(error, sending: true);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = _getErrorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _verifyCode() async {
    if (!_canVerify) return;

    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final verified = await ApiService.verifyEmail(
        code: _codeController.text.trim(),
      );

      if (!mounted) return;

      if (!verified) {
        throw Exception(
          'Email verification was not confirmed.',
        );
      }

      _countdownTimer?.cancel();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Email address verified successfully.',
          ),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pushNamedAndRemoveUntil(
        context,
        SkillSyncRoutes.home,
        (route) => false,
      );
    } on ApiException catch (error) {
      await _handleApiError(error, sending: false);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = _getErrorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  Future<void> _signOut() async {
    if (_isBusy) return;

    setState(() {
      _isSigningOut = true;
      _errorMessage = null;
    });

    try {
      await SecureStorageService.deleteToken();

      if (!mounted) return;

      _countdownTimer?.cancel();

      Navigator.pushNamedAndRemoveUntil(
        context,
        SkillSyncRoutes.login,
        (route) => false,
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = _getErrorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() => _isSigningOut = false);
      }
    }
  }

  Widget _buildMessage({
    required String message,
    required bool isError,
  }) {
    final color = isError
        ? Colors.red.shade700
        : Colors.green.shade700;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isError
            ? Colors.red.shade50
            : Colors.green.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError
                ? Icons.error_outline
                : Icons.check_circle_outline,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontSize: 13,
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
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FC),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Verify Email'),
          centerTitle: true,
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
                        'Verify your email',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF172033),
                            ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        _codeSent
                            ? 'Enter the six-digit verification '
                                'code sent to your email address.'
                            : 'Request a six-digit verification '
                                'code to verify your email address.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(
                              color: Colors.grey.shade600,
                            ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        widget.email,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF3157D5),
                        ),
                      ),

                      const SizedBox(height: 32),

                      TextFormField(
                        controller: _codeController,
                        enabled: !_isBusy && !_requiresNewCode,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [
                          AutofillHints.oneTimeCode,
                        ],
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          letterSpacing: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Six-digit verification code',
                          hintText: '000000',
                          prefixIcon: Icon(Icons.lock_outline),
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
                        onFieldSubmitted: (_) {
                          if (!_isBusy) {
                            _verifyCode();
                          }
                        },
                      ),

                      if (_codeSent) ...[
                        const SizedBox(height: 12),

                        Text(
                          _expirySeconds > 0
                              ? 'Code expires in '
                                  '${_formatTime(_expirySeconds)}'
                              : 'The code may have expired. '
                                  'Request a new code if needed.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: _expirySeconds > 0
                                ? Colors.grey.shade600
                                : Colors.red.shade700,
                          ),
                        ),
                      ],

                      if (_remainingAttempts != null && !_requiresNewCode) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Remaining attempts: $_remainingAttempts',
                          textAlign: TextAlign.center,
                        ),
                      ],
                      if (_requiresNewCode) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Request a new verification code to continue.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                      if (_verifySeconds > 0) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Verification available in ${_formatTime(_verifySeconds)}',
                          textAlign: TextAlign.center,
                        ),
                      ],

                      if (_errorMessage != null) ...[
                        const SizedBox(height: 16),

                        _buildMessage(
                          message: _errorMessage!,
                          isError: true,
                        ),
                      ],

                      if (_successMessage != null) ...[
                        const SizedBox(height: 16),

                        _buildMessage(
                          message: _successMessage!,
                          isError: false,
                        ),
                      ],

                      const SizedBox(height: 24),

                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed:
                              _canVerify ? _verifyCode : null,
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                const Color(0xFF3157D5),
                          ),
                          child: _isVerifying
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Verify Email',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      Text(
                        _codeSent
                            ? "Didn't receive the code?"
                            : 'Need a verification code?',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.grey.shade600,
                        ),
                      ),

                      const SizedBox(height: 4),

                      TextButton(
                        onPressed: _isBusy ||
                                _resendSeconds > 0
                            ? null
                            : _sendCode,
                        child: _isSending
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _resendSeconds > 0
                                    ? 'Resend code in '
                                        '${_formatTime(_resendSeconds)}'
                                    : _codeSent
                                        ? 'Resend Code'
                                        : 'Send Verification Code',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),

                      const SizedBox(height: 16),

                      const Divider(
                        color: Color(0xFFE9ECF2),
                      ),

                      const SizedBox(height: 16),

                      Text(
                        'Check your spam or junk folder if you '
                        'cannot find the verification email.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),

                      const SizedBox(height: 24),

                      TextButton.icon(
                        onPressed: _isBusy ? null : _signOut,
                        icon: const Icon(Icons.logout),
                        label: Text(
                          _isSigningOut
                              ? 'Signing out...'
                              : 'Sign Out',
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
