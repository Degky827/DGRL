String studentKey(String input) {
  final id = input.trim().toLowerCase();
  if (id.isEmpty) return '';
  return id.startsWith('bdu') ? id : 'bdu$id';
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
