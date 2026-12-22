import 'package:flutter_test/flutter_test.dart';
import 'package:grade/features/student/data/semesters.dart';

void main() {
  test('terms use year and season instead of alphabetical order', () {
    expect(
      ['Spring 2026', 'Fall 2026', 'Summer 2025']..sort(compareSemesters),
      ['Summer 2025', 'Spring 2026', 'Fall 2026'],
    );
  });
  test('numeric and Roman terms sort in academic order', () {
    expect(
      compareSemesters('Semester II 2026', 'Semester 10 2026'),
      lessThan(0),
    );
    expect(compareSemesters('Term III', 'Term II'), greaterThan(0));
  });
  test('catalog merges legacy course names and managed semesters', () {
    expect(
      semesterCatalog(
        [' Spring   2025 ', 'spring 2025', 'Fall 2024'],
        {
          'spring 2025': {'name': 'Spring 2025', 'open': false},
          'fall 2026': {'name': 'Fall 2026', 'open': true},
        },
      ),
      {
        'spring 2025': 'Spring 2025',
        'fall 2024': 'Fall 2024',
        'fall 2026': 'Fall 2026',
      },
    );
  });
}
