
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
