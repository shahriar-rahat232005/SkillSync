
class AppValidators {
  AppValidators._();

  static String? requiredField(
    String? value, {
    String fieldName = 'This field',
  }) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required.';
    }

    return null;
  }

  // Username validation (used during registration).
  static String? username(String? value) {
    final requiredError = requiredField(
      value,
      fieldName: 'Username',
    );

    if (requiredError != null) {
      return requiredError;
    }

    final usernameValue = value!.trim();

    if (usernameValue.length < 3) {
      return 'Username must be at least 3 characters.';
    }

    if (usernameValue.length > 30) {
      return 'Username must not exceed 30 characters.';
    }

    final usernamePattern = RegExp(
      r'^[A-Za-z0-9_]+$',
    );

    if (!usernamePattern.hasMatch(usernameValue)) {
      return 'Username can contain only letters, numbers, and underscores.';
    }

    return null;
  }

  // Email validation (used during registration).
  static String? email(String? value) {
    final requiredError = requiredField(
      value,
      fieldName: 'Email',
    );

    if (requiredError != null) {
      return requiredError;
    }

    final emailValue = value!.trim();

    final emailPattern = RegExp(
      r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$",
    );

    if (!emailPattern.hasMatch(emailValue)) {
      return 'Enter a valid email address.';
    }

    return null;
  }

  // Login validation (accepts email OR username).
  static String? loginIdentifier(String? value) {
    final requiredError = requiredField(
      value,
      fieldName: 'Email or username',
    );

    if (requiredError != null) {
      return requiredError;
    }

    final identifier = value!.trim();

    final emailPattern = RegExp(
      r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$",
    );

    final usernamePattern = RegExp(
      r'^[A-Za-z0-9_]{3,30}$',
    );

    if (!emailPattern.hasMatch(identifier) &&
        !usernamePattern.hasMatch(identifier)) {
      return 'Enter a valid email address or username.';
    }

    return null;
  }

  // Password validation.
  static String? password(String? value) {
    final requiredError = requiredField(
      value,
      fieldName: 'Password',
    );

    if (requiredError != null) {
      return requiredError;
    }

    if (value!.length < 8) {
      return 'Password must be at least 8 characters.';
    }

    return null;
  }

  // Confirm password validation.
  static String? confirmPassword(
    String? value,
    String originalPassword,
  ) {
    final requiredError = requiredField(
      value,
      fieldName: 'Confirm password',
    );

    if (requiredError != null) {
      return requiredError;
    }

    if (value != originalPassword) {
      return 'Passwords do not match.';
    }

    return null;
  }
}
