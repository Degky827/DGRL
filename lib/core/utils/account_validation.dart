String? recoveryError(String? input) {
  final value = (input ?? '').trim().toLowerCase();
  if (value.isEmpty) return 'Enter your university ID or email';
  if (value.contains('@')) {
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) {
      return 'Enter a valid email address';
    }
    return null;
  }
  final id = value.startsWith('bdu') ? value : 'bdu$value';
  if (id.length > 64 || !RegExp(r'^bdu[a-z0-9_-]+$').hasMatch(id)) {
    return 'Enter a valid university ID';
  }
  return null;
}

String? phoneError(String? input) {
  final text = input?.trim() ?? '';
  if (text.isEmpty) return null;
  final number = text.replaceAll(RegExp(r'[ ()-]'), '');
  if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(number)) {
    return 'Enter 7–15 digits with an optional leading +';
  }
  return null;
}

String? passwordError(String current, String next, String repeat) {
  if (current.isEmpty) return 'Enter your current password';
  if (next.trim().isEmpty || next.length < 6) {
    return 'Use at least 6 characters for your new password';
  }
  if (current == next) return 'Choose a different password';
  if (next != repeat) return 'New passwords do not match';
  return null;
}

String accountError(String code) => switch (code) {
  'wrong-password' ||
  'invalid-credential' ||
  'invalid-login-credentials' => 'Check your current password.',
  'weak-password' ||
  'password-does-not-meet-requirements' => 'Choose a stronger password.',
  'too-many-requests' => 'Too many attempts. Try again later.',
  'network-request-failed' ||
  'unavailable' => 'Check your connection and try again.',
  'requires-recent-login' ||
  'user-token-expired' => 'Sign in again to continue.',
  _ => 'Could not update your password. Please try again.',
};

String? ageError(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  if (!RegExp(r'^\d+$').hasMatch(value) || (int.tryParse(value) ?? 0) <= 0) {
    return 'Enter a positive whole number';
  }
  return null;
}
