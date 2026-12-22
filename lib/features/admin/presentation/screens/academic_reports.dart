import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../../student/data/grade_summary.dart';
import '../../../student/data/semesters.dart';

class AcademicReports extends StatefulWidget {
  final List<String> semesters;
  const AcademicReports({super.key, required this.semesters});
  @override
  State<AcademicReports> createState() => _ReportsState();
}

class _ReportsState extends State<AcademicReports> {
  late final terms =
      widget.semesters.where((s) => s.trim().isNotEmpty).toSet().toList()
        ..sort((a, b) => compareSemesters(b, a));
  late String term = terms.first;
  String course = '';
  late Stream<QuerySnapshot<Map<String, dynamic>>> results = query();
  Stream<QuerySnapshot<Map<String, dynamic>>> query() => FirebaseFirestore
      .instance
      .collection('grades')
      .where('semester', isEqualTo: term)
      .snapshots();
  void refresh() => setState(() {
    results = query();
  });
  Widget filter(
    String title,
    List<String> options,
    String value,
    ValueChanged<String> change,
  ) => InputDecorator(
    decoration: InputDecoration(
      labelText: title,
      border: const OutlineInputBorder(),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: value,
        isExpanded: true,
        isDense: true,
        items: [
          for (final item in options)
            DropdownMenuItem(
              value: item,
              child: Text(
                item.isEmpty ? 'All courses' : item,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (s) {
          if (s != null) change(s);
        },
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Academic reports'),
      actions: [
        if (terms.isNotEmpty)
          IconButton(
            onPressed: refresh,
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
          ),
      ],
    ),
    body: terms.isEmpty
        ? const Center(child: Text('Add a course or semester to get started.'))
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 850),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  filter('Semester', terms, term, (s) {
                    term = s;
                    course = '';
                    refresh();
                  }),
                  const SizedBox(height: 20),
                  StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    key: ValueKey(term),
                    stream: results,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Text(
                          'Could not load grades. Check access and refresh.',
                        );
                      }
                      if (!snapshot.hasData) {
                        return const LinearProgressIndicator();
                      }
                      final rows = snapshot.data!.docs
                          .map((d) => d.data())
                          .toList();
                      if (rows.isEmpty) {
                        return const Text(
                          'No grades recorded for this semester.',
                        );
                      }
                      String code(Map<String, dynamic> row) =>
                          row['course_code'] is String
                          ? (row['course_code'] as String).trim().toUpperCase()
                          : '';
                      final options =
                          rows
                              .map(code)
                              .where((s) => s.isNotEmpty)
                              .toSet()
                              .toList()
                            ..sort();
                      final selected = options.contains(course) ? course : '';
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          filter(
                            'Course',
                            ['', ...options],
                            selected,
                            (s) => setState(() => course = s),
                          ),
                          GradeBreakdown(
                            summary: GradeSummary(
                              rows.where(
                                (r) => selected.isEmpty || code(r) == selected,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
  );
}

class GradeBreakdown extends StatelessWidget {
  final GradeSummary summary;
  const GradeBreakdown({super.key, required this.summary});
  @override
  Widget build(BuildContext context) {
    final s = summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        if (s.skipped > 0) Text('Excluded invalid records: ${s.skipped}'),
        if (s.total > 0) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  for (final item in [
                    ('Students', s.students.length.toString()),
                    ('Course results', s.total.toString()),
                    ('Average score', '${s.mean!.toStringAsFixed(1)} / 100'),
                    ('Pass rate', '${s.passRate!.toStringAsFixed(1)}%'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(child: Text(item.$1)),
                          Text(
                            item.$2,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Grade distribution',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Text('Each course result counts once. F is a failing grade.'),
          for (final grade in GradeSummary.letters)
            if (s.counts.containsKey(grade))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    SizedBox(width: 40, child: Text(grade)),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: s.counts[grade]! / s.total,
                        minHeight: 10,
                        borderRadius: BorderRadius.circular(6),
                        color: grade == 'F'
                            ? Colors.red.shade700
                            : Colors.indigo,
                      ),
                    ),
                    SizedBox(
                      width: 60,
                      child: Text(
                        '${s.counts[grade]}',
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}
