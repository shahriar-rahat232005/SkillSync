
import 'dart:async';

import 'package:flutter/material.dart';

import '../app/routes.dart';
import '../core/utils/validators.dart';
import '../services/api_service.dart';
import '../widgets/forms/app_password_field.dart';
import '../widgets/forms/app_text_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _rememberMe = false;
  bool _isLoading = false;

  Timer? _retryTimer;
  DateTime? _retryAvailableAt;

  int _retrySeconds = 0;

  // Determine whether login is temporarily restricted.
  bool get _isRateLimited =>
      _retryAvailableAt != null &&
      DateTime.now().isBefore(_retryAvailableAt!);

  // Start a cooldown using the backend's Retry-After value.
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

  // Display a user-friendly login error.
  void _showError(String message) {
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
    _passwordController.dispose();
    super.dispose();
  }

  // Authenticate the user and check email verification.
  Future<void> _signIn() async {
    // Prevent duplicate or rate-limited login submissions.
    if (_isLoading || _isRateLimited) return;

    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final response = await ApiService.login(
        identifier: _emailController.text.trim(),
        password: _passwordController.text,
      );

      if (!mounted) return;

      // Validate the login response.
      if (response['success'] != true) {
        throw Exception('Unable to sign in.');
      }

      final responseData = response['data'];

      if (responseData is! Map<String, dynamic>) {
        throw Exception('Invalid login response from server.');
      }

      final user = responseData['user'];

      if (user is! Map<String, dynamic>) {
        throw Exception('User information was not received.');
      }

      // Retrieve email and verification status.
      final email = user['email'];
      final isEmailVerified = user['isEmailVerified'];

      if (email is! String ||
          email.trim().isEmpty ||
          isEmailVerified is! bool) {
        throw Exception('Invalid user information.');
      }

      // Redirect unverified users to email verification.
      if (!isEmailVerified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please verify your email address to continue.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );

        Navigator.pushNamedAndRemoveUntil(
          context,
          SkillSyncRoutes.emailVerification,
          (route) => false,
          arguments: email,
        );

        return;
      }

      // Verified users can access the home screen.
      final message = response['message'];

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message is String && message.isNotEmpty
                ? message
                : 'Login successful',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );

      Navigator.pushNamedAndRemoveUntil(
        context,
        SkillSyncRoutes.home,
        (route) => false,
      );
    } on ApiException catch (error) {
      if (!mounted) return;

      // Respect the backend's login rate limit.
      if (error.statusCode == 429) {
        final retryAfter = error.retryAfterSeconds;

        if (retryAfter != null && retryAfter > 0) {
          _startRetryCooldown(retryAfter);
        }
      }

      // Display the structured API error message.
      _showError(error.message);
    } catch (error) {
      if (!mounted) return;

      _showError(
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

  void _forgotPassword() {
    if (_isLoading) return;

    Navigator.pushNamed(
      context,
      SkillSyncRoutes.forgotPassword,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sign In'),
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.groups_rounded,
                      size: 64,
                      color: Color(0xFF3157D5),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      'Welcome back!',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),

                    Text(
                      'Sign in to continue your collaboration journey.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(
                            color: Colors.grey.shade600,
                          ),
                    ),
                    const SizedBox(height: 32),

                    // Email or username field.
                    AppTextField(
                      controller: _emailController,
                      label: 'Email or username',
                      hint: 'Enter your email or username',
                      keyboardType: TextInputType.emailAddress,
                      prefixIcon: Icons.alternate_email_rounded,
                      validator: AppValidators.loginIdentifier,
                      enabled: !_isLoading,
                    ),
                    const SizedBox(height: 20),

                    // Password field.
                    AppPasswordField(
                      controller: _passwordController,
                      validator: AppValidators.password,
                    ),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Expanded(
                          child: CheckboxListTile(
                            value: _rememberMe,
                            onChanged: _isLoading
                                ? null
                                : (value) {
                                    setState(() {
                                      _rememberMe = value ?? false;
                                    });
                                  },
                            controlAffinity:
                                ListTileControlAffinity.leading,
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Remember me'),
                          ),
                        ),
                        TextButton(
                          onPressed:
                              _isLoading ? null : _forgotPassword,
                          child: const Text('Forgot password?'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Display the remaining login cooldown.
                    if (_retrySeconds > 0) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF7ED),
                          borderRadius: BorderRadius.circular(12),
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
                                'Too many login requests. '
                                'Please try again in '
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

                    // Sign-in button.
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _isLoading || _isRateLimited
                            ? null
                            : _signIn,
                        child: _isLoading
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _retrySeconds > 0
                                    ? 'Try again in '
                                        '${_formatRetryTime(_retrySeconds)}'
                                    : 'Sign In',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Navigate to registration.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Flexible(
                          child: Text(
                            "Don't have an account?",
                          ),
                        ),
                        TextButton(
                          onPressed: _isLoading
                              ? null
                              : () {
                                  Navigator.pushNamed(
                                    context,
                                    SkillSyncRoutes.register,
                                  );
                                },
                          child: const Text('Create account'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
