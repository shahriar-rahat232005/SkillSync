import 'dart:async';

import 'package:flutter/material.dart';

import '../app/routes.dart';
import '../services/api_service.dart';
import '../services/socket_service.dart';

class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> user;

  const EditProfileScreen({
    super.key,
    required this.user,
  });

  @override
  State<EditProfileScreen> createState() =>
      _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _fullNameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;

  late final String _originalEmail;

  bool _isSaving = false;
  Timer? _retryTimer;
  DateTime? _retryAt;
  int _retrySeconds = 0;

  bool get _isRateLimited =>
      _retryAt != null && DateTime.now().isBefore(_retryAt!);

  void _startCooldown(int seconds) {
    if (!mounted || seconds <= 0) return;
    _retryTimer?.cancel();
    _retryAt = DateTime.now().add(Duration(seconds: seconds));
    setState(() => _retrySeconds = seconds);
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final ms = _retryAt!.difference(DateTime.now()).inMilliseconds;
      final remaining = ms > 0 ? (ms / 1000).ceil() : 0;
      setState(() => _retrySeconds = remaining);
      if (remaining == 0) {
        timer.cancel();
        _retryTimer = null;
        _retryAt = null;
      }
    });
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> _recoverSession(String message) async {
    try {
      final user = await ApiService.restoreSession();
      if (!mounted) return;
      if (user == null) {
        SocketService.disconnectAll();
        Navigator.pushNamedAndRemoveUntil(
          context, SkillSyncRoutes.login, (route) => false,
        );
        return;
      }
      if (user['isEmailVerified'] == false) {
        SocketService.disconnectAll();
        Navigator.pushNamedAndRemoveUntil(
          context, SkillSyncRoutes.emailVerification, (route) => false,
          arguments: user['email'],
        );
        return;
      }
      _showError(message);
    } catch (_) {
      _showError('Unable to check your session. Please try again.');
    }
  }

  @override
  void initState() {
    super.initState();

    _originalEmail =
        widget.user['email']?.toString().trim().toLowerCase() ?? '';

    _fullNameController = TextEditingController(
      text: widget.user['fullName']?.toString() ?? '',
    );

    _usernameController = TextEditingController(
      text: widget.user['username']?.toString() ?? '',
    );

    _emailController = TextEditingController(
      text: widget.user['email']?.toString() ?? '',
    );

    _phoneController = TextEditingController(
      text: widget.user['phone']?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();

    super.dispose();
  }

  // Determine whether the email address has actually changed.
  bool get _hasEmailChanged {
    return _emailController.text.trim().toLowerCase() !=
        _originalEmail;
  }

  // Request the current password before changing the email.
  Future<String?> _requestCurrentPassword() async {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return const _ConfirmEmailChangeDialog();
      },
    );
  }

  // Save the updated profile.
  Future<void> _saveProfile() async {
    if (_isSaving || _isRateLimited) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    final fullName = _fullNameController.text.trim();

    final username =
        _usernameController.text.trim().toLowerCase();

    final email =
        _emailController.text.trim().toLowerCase();

    final phone = _phoneController.text.trim();

    final emailChanged = email != _originalEmail;

    String? currentPassword;

    setState(() {
      _isSaving = true;
    });

    try {
      // Require password confirmation only for email changes.
      if (emailChanged) {
        currentPassword = await _requestCurrentPassword();

        if (!mounted) return;

        // The user cancelled the password confirmation dialog.
        if (currentPassword == null) {
          return;
        }
      }

      final updatedUser = await ApiService.updateProfile(
        fullName: fullName,
        username: username,
        email: email,
        phone: phone.isEmpty ? null : phone,
        currentPassword: currentPassword,
      );

      final updatedEmail = updatedUser['email'];

      final isEmailVerified =
          updatedUser['isEmailVerified'];

      if (updatedEmail is! String ||
          updatedEmail.trim().isEmpty ||
          isEmailVerified is! bool) {
        throw Exception(
          'Invalid updated user information.',
        );
      }

      // Disconnect real-time connections when verification is required.
      if (!isEmailVerified) {
        SocketService.disconnectAll();
      }

      if (!mounted) return;

      // Require email verification before accessing the app.
      if (!isEmailVerified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Profile updated. Please verify your email address.',
            ),
            backgroundColor: Colors.green,
          ),
        );

        Navigator.pushNamedAndRemoveUntil(
          context,
          SkillSyncRoutes.emailVerification,
          (route) => false,
          arguments: updatedEmail,
        );

        return;
      }

      // Normal profile update.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Profile updated successfully!',
          ),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, updatedUser);
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 429) {
        final seconds = error.retryAfterSeconds;
        if (seconds != null && seconds > 0) {
          _startCooldown(seconds);
        }
      }
      if (error.statusCode == 401 ||
          error.statusCode == 403 ||
          error.statusCode == 409) {
        await _recoverSession(error.message);
      } else {
        _showError(error.message);
      }
    } catch (_) {
      _showError('Unable to update your profile. Please try again.');
    } finally {
      currentPassword = null;

      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  String? _validateFullName(String? value) {
    if (value == null || value.trim().length < 2) {
      return 'Full name must contain at least 2 characters';
    }

    if (value.trim().length > 100) {
      return 'Full name cannot exceed 100 characters';
    }

    return null;
  }

  String? _validateUsername(String? value) {
    final username = value?.trim() ?? '';

    if (!RegExp(r'^[a-zA-Z0-9_]{3,30}$')
        .hasMatch(username)) {
      return 'Use 3-30 letters, numbers, or underscores';
    }

    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.length > 191 ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
            .hasMatch(email)) {
      return 'Enter a valid email address';
    }

    return null;
  }

  String? _validatePhone(String? value) {
    final phone = value?.trim() ?? '';

    if (phone.isEmpty) return null;

    if (!RegExp(r'^\+?[0-9]{7,15}$')
        .hasMatch(phone)) {
      return 'Enter a valid phone number';
    }

    return null;
  }

  // Display a warning when the email address changes.
  Widget _buildEmailChangeNotice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFFD591),
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            color: Color(0xFFB45309),
            size: 22,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Changing your email address requires your '
              'current password. You must verify the new '
              'email address before continuing to SkillSync.',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Color(0xFF92400E),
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
      canPop: !_isSaving,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Edit Profile'),
          centerTitle: true,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Update your information',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    'Keep your SkillSync profile up to date.',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                  ),

                  const SizedBox(height: 28),

                  _buildTextField(
                    controller: _fullNameController,
                    label: 'Full Name',
                    icon: Icons.person_outline,
                    validator: _validateFullName,
                  ),

                  const SizedBox(height: 18),

                  _buildTextField(
                    controller: _usernameController,
                    label: 'Username',
                    icon: Icons.alternate_email,
                    validator: _validateUsername,
                  ),

                  const SizedBox(height: 18),

                  _buildTextField(
                    controller: _emailController,
                    label: 'Email Address',
                    icon: Icons.email_outlined,
                    keyboardType:
                        TextInputType.emailAddress,
                    validator: _validateEmail,
                    onChanged: (_) {
                      setState(() {});
                    },
                  ),

                  if (_hasEmailChanged) ...[
                    const SizedBox(height: 12),
                    _buildEmailChangeNotice(),
                  ],

                  const SizedBox(height: 18),

                  _buildTextField(
                    controller: _phoneController,
                    label: 'Phone Number (Optional)',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    validator: _validatePhone,
                  ),

                  const SizedBox(height: 32),

                  if (_retrySeconds > 0) ...[
                    Text(
                      'Please try again in ${_retrySeconds}s.',
                      style: const TextStyle(color: Color(0xFF92400E)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed:
                          _isSaving || _isRateLimited ? null : _saveProfile,
                      child: _isSaving
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Save Changes',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight:
                                    FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String? Function(String?) validator,
    TextInputType keyboardType = TextInputType.text,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      enabled: !_isSaving,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}

// Password confirmation dialog for email changes.
class _ConfirmEmailChangeDialog extends StatefulWidget {
  const _ConfirmEmailChangeDialog();

  @override
  State<_ConfirmEmailChangeDialog> createState() =>
      _ConfirmEmailChangeDialogState();
}

class _ConfirmEmailChangeDialogState
    extends State<_ConfirmEmailChangeDialog> {
  final _formKey = GlobalKey<FormState>();

  final _passwordController = TextEditingController();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();

    super.dispose();
  }

  void _confirmPassword() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final password = _passwordController.text;

    Navigator.pop(context, password);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(
        Icons.lock_outline,
        size: 32,
        color: Color(0xFF3157D5),
      ),
      title: const Text('Confirm your password'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              const Text(
                'For your account security, enter your '
                'current password to change your email address.',
              ),

              const SizedBox(height: 20),

              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) {
                  _confirmPassword();
                },
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Enter your current password';
                  }

                  return null;
                },
                decoration: InputDecoration(
                  labelText: 'Current Password',
                  prefixIcon:
                      const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    onPressed: () {
                      setState(() {
                        _obscurePassword =
                            !_obscurePassword;
                      });
                    },
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                  border: OutlineInputBorder(
                    borderRadius:
                        BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _confirmPassword,
          child: const Text('Confirm'),
        ),
      ],
    );
  }
}