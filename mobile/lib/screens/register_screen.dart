import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';

import '../core/utils/validators.dart';
import '../widgets/forms/app_password_field.dart';
import '../widgets/forms/app_text_field.dart';

// Possible username availability states.
enum UsernameStatus {
  idle,
  checking,
  available,
  unavailable,
  error,
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _acceptedTerms = false;
  bool _isLoading = false;

  // Real-time username availability.
  Timer? _usernameDebounce;

  UsernameStatus _usernameStatus = UsernameStatus.idle;

  String? _checkedUsername;

  int _usernameRequestId = 0;
  String? _usernameError;
  Timer? _cooldownTimer;
  DateTime? _usernameRetryAt;
  DateTime? _registrationRetryAt;

  int _remainingSeconds(DateTime? deadline) {
    if (deadline == null) return 0;
    final milliseconds = deadline.difference(DateTime.now()).inMilliseconds;
    return milliseconds > 0 ? (milliseconds / 1000).ceil() : 0;
  }

  int get _usernameRetrySeconds => _remainingSeconds(_usernameRetryAt);
  int get _registrationRetrySeconds => _remainingSeconds(_registrationRetryAt);

  void _startCooldown(int seconds, {required bool usernameCheck}) {
    if (!mounted || seconds <= 0) return;
    final deadline = DateTime.now().add(Duration(seconds: seconds));
    setState(() {
      if (usernameCheck) {
        if (_usernameRetryAt == null || deadline.isAfter(_usernameRetryAt!)) {
          _usernameRetryAt = deadline;
        }
        _usernameDebounce?.cancel();
        _usernameRequestId++;
        if (_usernameStatus == UsernameStatus.checking) {
          _usernameStatus = UsernameStatus.error;
        }
      } else {
        _registrationRetryAt = deadline;
      }
    });
    _cooldownTimer ??= Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_usernameRetrySeconds == 0) _usernameRetryAt = null;
        if (_registrationRetrySeconds == 0) _registrationRetryAt = null;
      });
      if (_usernameRetryAt == null && _registrationRetryAt == null) {
        timer.cancel();
        _cooldownTimer = null;
      }
    });
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  // Called whenever the username changes.
  void _onUsernameChanged(String value) {
    _usernameDebounce?.cancel();

    // Invalidate previous API requests.
    final requestId = ++_usernameRequestId;

    final username = value.trim().toLowerCase();

    final validationError = AppValidators.username(value);

    setState(() {
      _checkedUsername = null;
      _usernameError = null;
      _usernameStatus = validationError != null
          ? UsernameStatus.idle
          : _usernameRetrySeconds > 0
              ? UsernameStatus.error
              : UsernameStatus.checking;
    });

    // Do not send requests for invalid usernames.
    if (validationError != null || _usernameRetrySeconds > 0) {
      return;
    }

    // Wait until the user stops typing.
    _usernameDebounce = Timer(
      const Duration(milliseconds: 500),
      () {
        _checkUsernameAvailability(
          username,
          requestId,
        );
      },
    );
  }

  // Check username availability using the backend API.
  Future<void> _checkUsernameAvailability(
    String username,
    int requestId,
  ) async {
    if (!mounted ||
        requestId != _usernameRequestId ||
        _usernameRetrySeconds > 0) {
      return;
    }
    try {
      final available = await ApiService.checkUsernameAvailability(
        username: username,
      );

      // Ignore outdated responses or disposed screens.
      if (!mounted ||
          requestId != _usernameRequestId ||
          _usernameController.text.trim().toLowerCase() != username) {
        return;
      }

      setState(() {
        _checkedUsername = username;

        _usernameStatus = available
            ? UsernameStatus.available
            : UsernameStatus.unavailable;
      });
    } catch (error) {
      // IP rate limits apply even if the username has since changed.
      if (mounted && error is ApiException && error.statusCode == 429) {
        final seconds = error.retryAfterSeconds;
        if (seconds != null && seconds > 0) {
          _startCooldown(seconds, usernameCheck: true);
        }
      }
      // Ignore errors from outdated requests.
      if (!mounted ||
          requestId != _usernameRequestId ||
          _usernameController.text.trim().toLowerCase() != username) {
        return;
      }

      setState(() {
        _checkedUsername = null;
        _usernameStatus = UsernameStatus.error;
        _usernameError = error is ApiException ? error.message : null;
      });
    }
  }

  // Username status icon.
  Widget? _buildUsernameStatusIcon() {
    switch (_usernameStatus) {
      case UsernameStatus.idle:
        return null;

      case UsernameStatus.checking:
        return const Padding(
          padding: EdgeInsets.all(14),
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Color(0xFF3157D5),
            ),
          ),
        );

      case UsernameStatus.available:
        return const Icon(
          Icons.check_circle_rounded,
          color: Color(0xFF16A34A),
        );

      case UsernameStatus.unavailable:
        return const Icon(
          Icons.cancel_rounded,
          color: Color(0xFFDC2626),
        );

      case UsernameStatus.error:
        return IconButton(
          tooltip: 'Retry username check',
          onPressed: _isLoading || _usernameRetrySeconds > 0
              ? null
              : () {
                  _onUsernameChanged(
                    _usernameController.text,
                  );
                },
          icon: const Icon(
            Icons.refresh_rounded,
            color: Color(0xFFD97706),
          ),
        );
    }
  }

  // Username availability feedback message.
  String? _getUsernameHelperText() {
    switch (_usernameStatus) {
      case UsernameStatus.idle:
        return null;

      case UsernameStatus.checking:
        return 'Checking username availability...';

      case UsernameStatus.available:
        if (_checkedUsername ==
            _usernameController.text.trim().toLowerCase()) {
          return 'Username is available.';
        }

        return null;

      case UsernameStatus.unavailable:
        return 'Username is already taken.';

      case UsernameStatus.error:
        if (_usernameRetrySeconds > 0) {
          return 'Retry username check in ${_usernameRetrySeconds}s.';
        }
        return _usernameError ?? 'Unable to check username. Tap the retry icon.';
    }
  }

  // Username feedback message style.
  TextStyle? _getUsernameHelperStyle() {
    switch (_usernameStatus) {
      case UsernameStatus.idle:
        return null;

      case UsernameStatus.checking:
        return const TextStyle(
          color: Color(0xFF687386),
          fontSize: 12,
        );

      case UsernameStatus.available:
        return const TextStyle(
          color: Color(0xFF16A34A),
          fontSize: 12,
          fontWeight: FontWeight.w500,
        );

      case UsernameStatus.unavailable:
        return const TextStyle(
          color: Color(0xFFDC2626),
          fontSize: 12,
          fontWeight: FontWeight.w500,
        );

      case UsernameStatus.error:
        return const TextStyle(
          color: Color(0xFFD97706),
          fontSize: 12,
        );
    }
  }

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _cooldownTimer?.cancel();

    // Invalidate any pending username request.
    _usernameRequestId++;

    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    super.dispose();
  }

  // Register a new user.
  Future<void> _register() async {
    // Prevent duplicate registration submissions.
    if (_isLoading || _registrationRetrySeconds > 0) return;

    FocusScope.of(context).unfocus();

    // Validate all registration fields.
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final username =
        _usernameController.text.trim().toLowerCase();

    if (_usernameRetrySeconds > 0 &&
        (_usernameStatus != UsernameStatus.available || _checkedUsername != username)) {
      _showError('Please retry the username check in ${_usernameRetrySeconds}s.');
      return;
    }

    // Wait for the username availability check.
    if (_usernameStatus == UsernameStatus.checking) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please wait while we check username availability.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Reject usernames that are already taken.
    if (_usernameStatus == UsernameStatus.unavailable &&
        _checkedUsername == username) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This username is already taken. Choose another username.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Require a successful check for the current username.
    if (_usernameStatus != UsernameStatus.available ||
        _checkedUsername != username) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please verify username availability before continuing.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );

      _onUsernameChanged(_usernameController.text);
      return;
    }

    // Ensure the user has accepted the terms.
    if (!_acceptedTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please accept the terms to continue.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final response = await ApiService.register(
        fullName: _nameController.text.trim(),
        username: username,
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        password: _passwordController.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            response['message'] ?? 'Account created successfully',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );

      final user = response['data']['user'] as Map<String, dynamic>;
      final email = user['email'] as String;

      Navigator.pushNamedAndRemoveUntil(
        context,
        '/verify-email',
        (route) => false,
        arguments: email,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 429) {
        final seconds = error.retryAfterSeconds;
        if (seconds != null && seconds > 0) {
          _startCooldown(seconds, usernameCheck: false);
        }
      }
      _showError(error.message);
      // A conflict may mean the previously available username was taken.
      if (error.statusCode == 409) {
        _onUsernameChanged(_usernameController.text);
      }
    } catch (error) {
      if (!mounted) return;
      _showError(error.toString().replaceFirst('Exception: ', ''));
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
    const primaryColor = Color(0xFF3157D5);
    const textColor = Color(0xFF172033);
    const mutedColor = Color(0xFF687386);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create account'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  alignment: Alignment.center,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: primaryColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(
                      Icons.groups_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                const Text(
                  'Join SkillSync',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 8),

                const Text(
                  'Create your account and find people '
                  'to build great things together.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: mutedColor,
                  ),
                ),
                const SizedBox(height: 28),

                // Full name field.
                AppTextField(
                  controller: _nameController,
                  label: 'Full name',
                  hint: 'Enter your full name',
                  prefixIcon: Icons.person_outline_rounded,
                  textCapitalization: TextCapitalization.words,
                  validator: (value) => AppValidators.requiredField(
                    value,
                    fieldName: 'Full name',
                  ),
                ),
                const SizedBox(height: 16),

                // Real-time username availability field.
                AppTextField(
                  controller: _usernameController,
                  label: 'Username',
                  hint: 'Choose a username',
                  prefixIcon: Icons.alternate_email_rounded,
                  validator: AppValidators.username,
                  enabled: !_isLoading,
                  onChanged: _onUsernameChanged,
                  suffixIcon: _buildUsernameStatusIcon(),
                  helperText: _getUsernameHelperText(),
                  helperStyle: _getUsernameHelperStyle(),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                ),
                const SizedBox(height: 16),

                // Email address field.
                AppTextField(
                  controller: _emailController,
                  label: 'Email address',
                  hint: 'you@example.com',
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Icons.email_outlined,
                  validator: AppValidators.email,
                ),
                const SizedBox(height: 16),

                // Phone number field.
                AppTextField(
                  controller: _phoneController,
                  label: 'Phone number (optional)',
                  hint: 'Enter your phone number',
                  keyboardType: TextInputType.phone,
                  prefixIcon: Icons.phone_outlined,
                  enabled: !_isLoading,
                  validator: (value) {
                    final phone = value?.trim() ?? '';
                    if (phone.isEmpty) return null;
                    if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(phone)) {
                      return 'Enter a valid phone number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Password field.
                AppPasswordField(
                  controller: _passwordController,
                  validator: AppValidators.password,
                ),
                const SizedBox(height: 16),

                // Confirm password field.
                AppPasswordField(
                  controller: _confirmPasswordController,
                  label: 'Confirm password',
                  validator: (value) => AppValidators.confirmPassword(
                    value,
                    _passwordController.text,
                  ),
                ),
                const SizedBox(height: 12),

                // Terms and conditions.
                CheckboxListTile(
                  value: _acceptedTerms,
                  onChanged: (value) {
                    setState(() {
                      _acceptedTerms = value ?? false;
                    });
                  },
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: primaryColor,
                  title: const Text(
                    'I agree to the terms and conditions.',
                    style: TextStyle(
                      fontSize: 13,
                      color: textColor,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                if (_registrationRetrySeconds > 0) ...[
                  Text(
                    'Too many registration requests. Try again in '
                    '${_registrationRetrySeconds}s.',
                    style: const TextStyle(color: Color(0xFFD97706)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                ],

                // Create account button.
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: _isLoading || _registrationRetrySeconds > 0
                        ? null : _register,
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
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
                            _registrationRetrySeconds > 0
                                ? 'Try again in ${_registrationRetrySeconds}s'
                                : 'Create Account',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 20),

                // Navigate to login screen.
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Already have an account? ',
                      style: TextStyle(color: mutedColor),
                    ),
                    TextButton(
                      onPressed: _isLoading ? null : () {
                        Navigator.pushNamed(context, '/login');
                      },
                      child: const Text('Log in'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
