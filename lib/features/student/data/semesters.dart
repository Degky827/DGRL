String semesterName(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ');
String semesterKey(String value) => semesterName(value).toLowerCase();

int compareSemesters(String a, String b) {
  int rank(String label) {
    final name = semesterKey(label);
    final year =
        int.tryParse(RegExp(r'\b\d{4}\b').firstMatch(name)?[0] ?? '') ?? 0;
    final season = RegExp(
      r'\b(winter|spring|summer|fall|autumn)\b',
    ).firstMatch(name)?[0];
    final number = RegExp(
      r'\b(?:semester|sem|term)\s*[-:]?\s*(\d{1,2}|iii|ii|i)\b',
    ).firstMatch(name)?[1];
    final order =
        const {
          'winter': 1,
          'spring': 2,
          'summer': 3,
          'fall': 4,
          'autumn': 4,
          'i': 1,
          'ii': 2,
          'iii': 3,
        }[season ?? number] ??
        int.tryParse(number ?? '') ??
        0;
    return year * 100 + order;
  }

  final result = rank(a).compareTo(rank(b));
  return result != 0 ? result : semesterKey(a).compareTo(semesterKey(b));
}

Map<String, String> semesterCatalog(
  Iterable<String> courses,
  Map<String, dynamic> settings,
) => {
  for (final name in courses)
    if (semesterKey(name).isNotEmpty) semesterKey(name): semesterName(name),
  for (final entry in settings.entries)
    if (entry.value is Map && entry.value['name'] is String)
      entry.key: entry.value['name'] as String
    else if (semesterKey(entry.key).isNotEmpty)
      entry.key: semesterName(entry.key),
};
