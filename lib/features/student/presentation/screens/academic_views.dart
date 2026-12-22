part of 'dashboard_screen.dart';

String _num(num n) => NumberFormat('0.##', 'en_US').format(n);
Widget _bar(double v, [Color color = blue]) => LinearProgressIndicator(
  value: v.clamp(0, 1),
  minHeight: 8,
  borderRadius: BorderRadius.circular(6),
  backgroundColor: const Color(0xffe8edf3),
  color: color,
);
Widget _banner(Widget child) => Container(
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(16),
    gradient: const LinearGradient(
      colors: [blue, sky],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
  ),
  padding: const EdgeInsets.all(24),
  child: child,
);
Widget _stats(List<(String, String)> items, {bool white = false}) => Wrap(
  spacing: 22,
  runSpacing: 12,
  alignment: WrapAlignment.spaceAround,
  children: [
    for (final i in items)
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          txt(i.$2, white ? 19 : 24, white ? Colors.white : blue, bold),
          txt(i.$1, 12, white ? Colors.white : muted),
        ],
      ),
  ],
);

class _Gauge extends CustomPainter {
  final double fraction;
  _Gauge(this.fraction);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height - 12),
      radius: size.width / 2 - 14,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24
      ..strokeCap = StrokeCap.round
      ..color = line;
    canvas.drawArc(rect, math.pi, math.pi, false, paint);
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        math.pi,
        math.pi * fraction,
        false,
        paint..color = blue,
      );
    }
  }

  @override
  bool shouldRepaint(_Gauge old) => old.fraction != fraction;
}

extension _AcademicViews on _Portal {
  Widget filterTerms() => SizedBox(
    width: 180,
    child: DropdownButtonFormField<String>(
      key: ValueKey(page),
      initialValue: p.semesters.contains(term) ? term : '',
      isExpanded: true,
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: line),
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      items: [
        for (final s in ['', ...p.semesters])
          DropdownMenuItem(
            value: s,
            child: txt(
              s.isEmpty ? (page == 1 ? 'All Semesters' : 'All (CGPA)') : s,
            ),
          ),
      ],
      onChanged: (v) => changeTerm(v ?? ''),
    ),
  );
  Widget gradeCard(Grade g) => panel(
    col([
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: col([
              Wrap(
                spacing: 8,
                children: [
                  txt(g.courseCode, 12, blue, bold),
                  txt(
                    '${p.getCourseInfo(g.courseCode)?.creditHours ?? "—"} cr',
                    12,
                    muted,
                  ),
                ],
              ),
              txt(title(g), 15, ink, bold),
              txt(g.semester, 12, muted),
            ]),
          ),
          badge(g.letterGrade),
        ],
      ),
      gap,
      Row(
        children: [
          Expanded(child: txt('Total Score', 12, muted)),
          txt('${_num(g.totalScore)} / 100', 12, ink, bold),
        ],
      ),
      const SizedBox(height: 6),
      _bar(g.totalScore / 100),
      const SizedBox(height: 12),
      Row(
        children: [
          for (final e in [
            ('Mid', g.midScore),
            ('Assign.', g.assignmentScore),
            ('Final', g.finalScore),
          ])
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    txt(e.$1, 12, muted),
                    txt(_num(e.$2), 14, ink, bold),
                  ],
                ),
              ),
            ),
        ],
      ),
    ]),
    tap: () => detail(g),
  );
  Widget gpaView(List<Grade> rows) {
    final avg = p.gpaFor(rows);
    return grid([
      panel(
        col([
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 12,
            children: [
              txt(term.isEmpty ? 'Cumulative GPA' : term, 16, ink, bold),
              filterTerms(),
            ],
          ),
          const SizedBox(height: 68),
          Center(
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                CustomPaint(
                  size: const Size(160, 92),
                  painter: _Gauge((avg ?? 0) / 4),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 57),
                  child: Column(
                    children: [
                      txt(fmt(avg), 44, blue, FontWeight.w700),
                      txt('out of 4.00', 14, muted),
                    ],
                  ),
                ),
              ],
            ),
          ),
          space,
          const Divider(color: line),
          gap,
          _stats([
            ('Total Credits', '${credits(rows)}'),
            (
              'Grade Points',
              avg == null ? '—' : (avg * credits(rows)).toStringAsFixed(1),
            ),
            ('Courses', '${rows.length}'),
          ]),
        ]),
      ),
      panel(
        col([
          Row(
            children: [
              const Icon(Icons.trending_up, color: blue, size: 20),
              const SizedBox(width: 8),
              Expanded(child: txt('Per-Semester GPA', 16, ink, bold)),
            ],
          ),
          gap,
          for (final s in p.semesters) termBar(s),
          const Divider(color: line),
          Row(
            children: [
              Expanded(child: txt('Overall CGPA', 14, muted)),
              txt(fmt(p.cgpa), 20, blue, bold),
            ],
          ),
        ]),
      ),
    ], count: 2);
  }

  Widget termBar(String s) {
    final grades = p.getGradesForSemester(s);
    final avg = p.gpaFor(grades);
    return col([
      Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 8,
              children: [
                txt(s, 14, ink, bold),
                txt(
                  '${grades.length} courses · ${credits(grades)} cr',
                  12,
                  muted,
                ),
              ],
            ),
          ),
          txt(fmt(avg), 14, blue, bold),
        ],
      ),
      const SizedBox(height: 7),
      _bar((avg ?? 0) / 4),
      gap,
    ]);
  }

  Widget identity() {
    final s = p.currentStudent;
    String value(String? v) => v == null || v.isEmpty ? '—' : v;
    return col([
      _banner(
        Wrap(
          spacing: 20,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(16),
              ),
              child: txt(
                name.characters.firstOrNull ?? 'S',
                24,
                Colors.white,
                bold,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                txt(name, 20, Colors.white, bold),
                txt(
                  '${value(s?.department)} · ${value(s?.batch)}',
                  14,
                  Colors.white,
                ),
                gap,
                _stats([
                  ('CGPA', fmt(p.cgpa)),
                  ('Semesters', '${p.semesters.length}'),
                  ('Courses', '${p.grades.length}'),
                ], white: true),
              ],
            ),
          ],
        ),
      ),
      gap,
      panel(
        col([
          txt('Personal Information', 16, ink, bold),
          gap,
          for (final item in [
            (Icons.person_outline, 'Full Name', name),
            (Icons.mail_outline, 'Email', s?.email),
            (Icons.school_outlined, 'Department', s?.department),
            (Icons.calendar_month, 'Batch', s?.batch),
            (Icons.badge_outlined, 'Student ID', s?.studentId),
            (Icons.phone_outlined, 'Phone', s?.phone),
          ]) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: blue.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(item.$1, color: blue, size: 18),
              ),
              title: txt(item.$2, 12, muted),
              subtitle: txt(value(item.$3), 14, ink, bold),
            ),
            const Divider(color: line),
          ],
          TextButton(
            onPressed: () => open(const ProfileScreen()),
            child: const Text('Profile settings'),
          ),
        ]),
      ),
    ]);
  }

  Widget report() {
    final s = p.currentStudent;
    return col([
      _banner(
        col([
          txt('Digital Grade-Report Locker', 18, Colors.white, bold),
          txt('Official Academic Transcript', 14, Colors.white),
          gap,
          const Divider(color: Colors.white24),
          gap,
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 12,
            spacing: 16,
            children: [
              for (final x in [
                ('Student Name', name),
                ('Student ID', s?.studentId ?? '—'),
                ('Department', s?.department ?? '—'),
                (
                  'Generated',
                  DateFormat.yMMMMd('en_US').format(DateTime.now()),
                ),
              ])
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    txt(x.$1, 12, Colors.white70),
                    txt(x.$2, 16, Colors.white, bold),
                  ],
                ),
            ],
          ),
        ]),
      ),
      gap,
      panel(
        _stats([
          ('CGPA', fmt(p.cgpa)),
          ('Semesters', '${p.semesters.length}'),
          ('Courses', '${p.grades.length}'),
          ('Total Credits', '${credits(p.grades)}'),
        ]),
        color: const Color(0xfff2f6fc),
      ),
      gap,
      for (final s in p.semesters) semester(s),
      TextButton(
        onPressed: () => open(const PdfExportScreen()),
        child: const Text('Export one semester'),
      ),
    ]);
  }

  Widget analytics() {
    final ranked = p.grades.toList()
      ..sort((a, b) => b.totalScore.compareTo(a.totalScore));
    if (ranked.isEmpty) return panel(txt('No results published yet'));
    final codes = ranked.map((g) => g.courseCode).toSet();
    return col([
      grid([
        panel(
          col([
            txt('GPA Trend Over Semesters', 17, ink, bold),
            txt('Your GPA progression each semester', 13, muted),
            gap,
            for (final s in p.semesters) termBar(s),
          ]),
        ),
        panel(
          col([
            txt('Strengths & Weaknesses', 17, ink, bold),
            txt('Score comparison across courses', 13, muted),
            gap,
            for (final pair in [
              ('Top Subject', ranked.first),
              ('Needs Attention', ranked.last),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: txt(pair.$1, 12, muted),
                subtitle: txt(pair.$2.courseCode, 15, ink, bold),
                trailing: txt(
                  '${_num(pair.$2.totalScore)}/100',
                  14,
                  blue,
                  bold,
                ),
              ),
          ]),
        ),
      ], count: 2),
      gap,
      panel(
        col([
          txt('Score Breakdown by Component', 17, ink, bold),
          txt('Mid, Assignment, and Final scores per course', 13, muted),
          DropdownButton<String>(
            value: codes.contains(term) ? term : '',
            isExpanded: true,
            items: [
              for (final code in ['', ...codes])
                DropdownMenuItem(
                  value: code,
                  child: txt(code.isEmpty ? 'All Courses' : code),
                ),
            ],
            onChanged: (v) => changeTerm(v ?? ''),
          ),
          gap,
          Wrap(
            spacing: 20,
            children: [
              txt('Mid', 13, blue, bold),
              txt('Assignment', 13, sky, bold),
              txt('Final', 13, green, bold),
              txt('Total', 13, ink, bold),
            ],
          ),
          gap,
          for (final g in ranked.where(
            (g) => term.isEmpty || g.courseCode == term,
          )) ...[
            txt(
              '${g.courseCode}   ·   ${_num(g.midScore)} + ${_num(g.assignmentScore)} + ${_num(g.finalScore)} = ${_num(g.totalScore)}',
              13,
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Row(
                children: [
                  for (final x in [
                    (g.midScore, blue),
                    (g.assignmentScore, sky),
                    (g.finalScore, green),
                    (100 - g.totalScore, line),
                  ])
                    if (x.$1 > 0)
                      Expanded(
                        flex: math.max(1, (x.$1 * 100).round()),
                        child: Container(height: 12, color: x.$2),
                      ),
                ],
              ),
            ),
            gap,
          ],
        ]),
      ),
      gap,
      panel(
        col([
          txt('Course Performance Ranking', 17, ink, bold),
          txt('Total score per course, sorted best to worst', 13, muted),
          gap,
          for (final g in ranked) ...[
            txt('${title(g)} · ${_num(g.totalScore)}/100'),
            _bar(
              g.totalScore / 100,
              g.totalScore >= 90
                  ? green
                  : g.totalScore >= 75
                  ? blue
                  : g.totalScore >= 60
                  ? gold
                  : Colors.red,
            ),
            gap,
          ],
          Wrap(
            spacing: 16,
            children: [
              txt('≥90 Excellent', 12, green),
              txt('≥75 Good', 12, blue),
              txt('≥60 Average', 12, gold),
              txt('<60 Needs Work', 12, Colors.red),
            ],
          ),
        ]),
      ),
    ]);
  }
}
