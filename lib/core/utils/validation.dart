String studentKey(String input) {
  final id = input.trim().toLowerCase();
  if (id.isEmpty) return '';
  return id.startsWith('bdu') ? id : 'bdu$id';
}

String? studentIdError(String? input, {bool allowAutoPrefix = true}) {
  final raw = (input ?? '').trim().toLowerCase();
  if (raw.isEmpty) return 'Enter a student ID (e.g. bdu1401234)';
  final normalized = allowAutoPrefix ? studentKey(raw) : raw;
  if (!normalized.startsWith('bdu')) {
    return 'Student ID must start with "bdu" (e.g. bdu1401234)';
  }
  if (normalized.length <= 3) {
    return 'Enter characters after "bdu" (e.g. bdu1401234)';
  }
  if (normalized.length > 64 || !RegExp(r'^bdu[a-z0-9_-]+$').hasMatch(normalized)) {
    return 'Use only letters, numbers, "-" or "_" after "bdu"';
  }
  return null;
}

String? requiredTextError(
  String? input,
  String label, {
  int minLength = 1,
  int maxLength = 120,
}) {
  final value = (input ?? '').trim();
  if (value.isEmpty) return '$label is required';
  if (value.length < minLength) {
    return '$label must be at least $minLength characters';
  }
  if (value.length > maxLength) {
    return '$label must be at most $maxLength characters';
  }
  return null;
}

String? emailError(String? input) {
  final email = (input ?? '').trim();
  if (email.isEmpty) return 'Enter an email address';
  if (email.length > 160 || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
    return 'Enter a valid email address';
  }
  return null;
}

String? courseCodeError(String? input) {
  final code = (input ?? '').trim();
  if (code.isEmpty) return 'Course code is required';
  if (code.length < 2 || code.length > 32) {
    return 'Course code must be 2–32 characters';
  }
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(code)) {
    return 'Use letters, numbers, "-" or "_" (no spaces or "/")';
  }
  return null;
}

String? creditsError(String? input) {
  final raw = (input ?? '').trim();
  if (raw.isEmpty) return 'Credit hours required';
  final n = int.tryParse(raw);
  if (n == null || n < 1 || n > 30) {
    return 'Enter a whole number between 1 and 30';
  }
  return null;
}

String? scoreError(String? input, {double max = 100}) {
  final raw = (input ?? '').trim();
  if (raw.isEmpty) return 'Score is required';
  final n = double.tryParse(raw);
  if (n == null || !n.isFinite || n < 0 || n > max) {
    return 'Enter a score between 0 and ${max.toInt()}';
  }
  return null;
}

bool validStudent(String id, String name, String age) =>
    RegExp(r'^bdu[a-z0-9_-]+$').hasMatch(id) &&
    id.length <= 64 &&
    name.trim().isNotEmpty &&
    (age.trim().isEmpty || (int.tryParse(age) ?? 0) > 0);
bool validCredits(String input) => (int.tryParse(input) ?? 0) > 0;
bool validMarks(String mid, String assignment, String exam) {
  final scores = [mid, assignment, exam].map(double.tryParse);
  return scores.every((x) => x != null && x.isFinite && x >= 0 && x <= 100) &&
      scores.fold<double>(0, (a, b) => a + b!) <= 100;
}
