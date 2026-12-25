import '../../data/student_activity.dart';
import '../../data/student_inbox.dart';
import '../../data/semesters.dart';
import '../../../pdf/data/report_stub.dart'
    if (dart.library.js_interop) '../../../pdf/data/report_web.dart';
import '../../data/firestore_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math' as math;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../../../pdf/data/transcript.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../app/router/app_router.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/student_portal_provider.dart';
import '../../domain/models/grade.dart';
import '../../../auth/presentation/screens/login_screen.dart';
import '../../../pdf/presentation/screens/pdf_export_screen.dart';
import 'profile_screen.dart';
import 'grade_breakdown_screen.dart';
part 'portal_services.dart';
part 'academic_views.dart';

const blue = Color(0xff0b50bf),
    sky = Color(0xff0ea5e9),
    green = Color(0xff22c55e),
    gold = Color(0xfff59e0b),
    ink = Color(0xff101828),
    muted = Color(0xff64748b),
    line = Color(0xffe3e7ec),
    bg = Color(0xfff6f7f9);
const labels = [
  'Dashboard',
  'My Grades',
  'GPA / CGPA',
  'History',
  'Profile',
  'PDF Report',
  'Analytics',
  'Calendar',
  'Attendance',
  'Registration',
  'Clearance',
  'Messages',
  'Alerts',
];
const icons = [
  Icons.dashboard_outlined,
  Icons.menu_book_outlined,
  Icons.calculate_outlined,
  Icons.history,
  Icons.person_outline,
  Icons.file_download_outlined,
  Icons.bar_chart,
  Icons.calendar_month_outlined,
  Icons.event_available_outlined,
  Icons.assignment_outlined,
  Icons.task_outlined,
  Icons.chat_bubble_outline,
  Icons.notifications_none,
];
const titles = [
  '',
  'My Grades',
  'GPA / CGPA',
  'Result History',
  'Profile',
  'PDF Report',
  'Analytics',
  'Academic Calendar',
  'Attendance',
  'Course Registration',
  'Clearance',
  'Messages',
  'Alerts',
];
const subtitles = [
  '',
  'View your academic results per course',
  'Your academic performance overview',
  'All your past academic records, semester by semester',
  'Your academic identity',
  'Preview and download your official academic transcript',
  'Visual insights into your academic performance',
  'Exams, deadlines, holidays and key dates',
  'Track your class attendance and punctuality',
  'Register for courses and track your enrollment status',
  'Submit and track your clearance requests',
  'Course channels, study groups, and direct messages',
  'Stay updated on your grades and announcements',
];
Widget txt(
  String s, [
  double size = 14,
  Color color = ink,
  FontWeight weight = FontWeight.w400,
]) => Builder(
  builder: (context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor = dark && color == ink
        ? const Color(0xfff1f5f9)
        : dark && color == muted
        ? const Color(0xff94a3b8)
        : color;
    return Text(
      s,
      style: TextStyle(
        fontSize: size,
        height: 1.38,
        color: effectiveColor,
        fontWeight: weight,
      ),
    );
  },
);
const bold = FontWeight.w600,
    gap = SizedBox(height: 16),
    space = SizedBox(height: 32);
Widget panel(
  Widget child, {
  double pad = 20,
  Color color = Colors.white,
  VoidCallback? tap,
}) => Builder(
  builder: (context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor =
        dark && color == Colors.white ? const Color(0xff1e293b) : color;
    final effectiveLine = dark ? const Color(0xff334155) : line;
    return Material(
      color: effectiveColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: effectiveLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tap,
        child: Padding(padding: EdgeInsets.all(pad), child: child),
      ),
    );
  },
);
Widget col(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: children,
);
Widget grid(List<Widget> children, {int count = 4}) => LayoutBuilder(
  builder: (_, c) {
    if (c.maxWidth < 80) return const SizedBox.shrink();
    final n = c.maxWidth < 510
        ? (count == 4 ? 2 : 1)
        : c.maxWidth < 760
        ? 2
        : count;
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        for (final w in children)
          SizedBox(width: (c.maxWidth - 16 * (n - 1)) / n, child: w),
      ],
    );
  },
);
Widget tileIcon(IconData icon, Color color, {double size = 44}) => Container(
  height: size,
  width: size,
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Icon(icon, color: Colors.white, size: 21),
);
String fmt(double? x) => x?.toStringAsFixed(2) ?? 'N/A';
Color gradeColor(String s) => s.startsWith('A')
    ? green
    : s.startsWith('B')
    ? blue
    : s.startsWith('C')
    ? gold
    : Colors.red;
Widget badge(String s) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  decoration: BoxDecoration(
    color: gradeColor(s).withValues(alpha: .09),
    borderRadius: BorderRadius.circular(30),
  ),
  child: txt(s, 14, gradeColor(s), FontWeight.w700),
);

class EnhancedStudentDashboard extends ConsumerStatefulWidget {
  final int initialIndex;
  const EnhancedStudentDashboard({super.key, this.initialIndex = 0});
  @override
  ConsumerState<EnhancedStudentDashboard> createState() => _Portal();
}

class _Portal extends ConsumerState<EnhancedStudentDashboard> {
  bool direct = false;

  Widget bell() {
    final inbox = ref.watch(studentInboxProvider);
    return IconButton(
      tooltip: 'Inbox',
      onPressed: () => select(12),
      icon: Badge.count(
        count: inbox?.unread ?? 0,
        isLabelVisible: (inbox?.unread ?? 0) > 0,
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
  late int page = widget.initialIndex;
  String term = '';
  final scroll = ScrollController();
  StudentPortalState get p => ref.read(studentPortalProvider);
  String get name => p.currentStudent?.fullName ?? 'Student';
  String get latest => p.semesters.lastOrNull ?? '';

  @override
  void didUpdateWidget(covariant EnhancedStudentDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex &&
        widget.initialIndex != page) {
      setState(() {
        direct = false;
        page = widget.initialIndex;
        term = '';
      });
    }
  }

  void select(int i) {
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      direct = false;
      page = i;
      term = '';
    });
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(AppRoutes.studentSectionPath(i));
    }
  }

  void open(Widget child) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => child));
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Widget sidebar(bool mobile, StudentInbox? inbox) => Container(
    width: 256,
    color: ink,
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              children: [
                tileIcon(Icons.school_outlined, blue, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: col([
                    txt('DGRL', 16, Colors.white, bold),
                    txt('Grade Report Locker', 12, Colors.blueGrey.shade300),
                  ]),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              children: [
                for (final group in const [
                  ('OVERVIEW', [0]),
                  ('ACADEMICS', [1, 2, 3, 6, 5]),
                  ('CAMPUS SERVICES', [7, 8, 9, 10]),
                  ('COMMUNICATION & ACCOUNT', [11, 12, 4]),
                ]) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 3),
                    child: Text(
                      group.$1,
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 0.9,
                        fontWeight: FontWeight.w700,
                        color: Colors.blueGrey.shade400,
                      ),
                    ),
                  ),
                  for (final i in group.$2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Material(
                        color: page == i ? blue : ink,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            if (mobile) Navigator.pop(context);
                            select(i);
                          },
                          child: SizedBox(
                            height: 36,
                            child: Row(
                              children: [
                                const SizedBox(width: 14),
                                Icon(
                                  icons[i],
                                  size: 18,
                                  color: page == i
                                      ? Colors.white
                                      : Colors.blueGrey.shade200,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    labels[i],
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      height: 1.3,
                                      color: page == i
                                          ? Colors.white
                                          : Colors.blueGrey.shade200,
                                      fontWeight:
                                          page == i ? bold : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (i == 12 && (inbox?.unread ?? 0) > 0) ...[
                                  Badge.count(count: inbox!.unread),
                                  const SizedBox(width: 12),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          const Divider(color: Colors.white10, height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: blue.withValues(alpha: .2),
                  child: txt(name.characters.firstOrNull ?? 'S', 13, sky),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: col([
                    txt(name, 14, Colors.white, bold),
                    txt('Student', 12, Colors.blueGrey.shade300),
                  ]),
                ),
                IconButton(
                  tooltip: ref.watch(themeProvider) == ThemeMode.dark
                      ? 'Switch to light mode'
                      : 'Switch to dark mode',
                  icon: Icon(
                    ref.watch(themeProvider) == ThemeMode.dark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    size: 18,
                    color: Colors.white70,
                  ),
                  onPressed: () =>
                      ref.read(themeProvider.notifier).toggleTheme(),
                ),
              ],
            ),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 32),
            leading: const Icon(Icons.logout, size: 18, color: Colors.white60),
            title: txt('Logout', 14, Colors.white70),
            onTap: () async {
              await ref.read(authSessionProvider.notifier).logout();
              if (!mounted) return;
              final router = GoRouter.maybeOf(context);
              if (router != null) {
                router.go(AppRoutes.login);
              } else {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (_) => false,
                );
              }
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final inbox = ref.watch(studentInboxProvider);
    final isDark = ref.watch(themeProvider) == ThemeMode.dark;
    final mobile = MediaQuery.sizeOf(context).width < 1024;
    final portalBg = isDark ? const Color(0xff0f172a) : bg;
    final portalSurface = isDark ? const Color(0xff1e293b) : Colors.white;
    final portalLine = isDark ? const Color(0xff334155) : line;
    final baseTheme = isDark ? ThemeData.dark() : ThemeData.light();
    return Theme(
      data: baseTheme.copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: blue,
          brightness: isDark ? Brightness.dark : Brightness.light,
        ).copyWith(primary: blue),
        dividerColor: portalLine,
      ),
      child: Scaffold(
        backgroundColor: portalBg,
        drawer: mobile ? Drawer(width: 256, child: sidebar(true, inbox)) : null,
        appBar: mobile
            ? AppBar(
                backgroundColor: portalSurface,
                foregroundColor: isDark ? Colors.white : ink,
                scrolledUnderElevation: 0,
                actions: [
                  IconButton(
                    tooltip: isDark ? 'Light mode' : 'Dark mode',
                    icon: Icon(
                      isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                    ),
                    onPressed: () =>
                        ref.read(themeProvider.notifier).toggleTheme(),
                  ),
                  bell(),
                ],
                toolbarHeight: 60,
                titleSpacing: 10,
                title: Row(
                  children: [
                    const Icon(Icons.school_outlined, color: blue, size: 20),
                    const SizedBox(width: 8),
                    txt('DGRL', 16, ink, bold),
                  ],
                ),
              )
            : null,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!mobile) sidebar(false, inbox),
            Expanded(
              child: SafeArea(
                child: SingleChildScrollView(
                  key: const ValueKey("portal-scroll"),
                  controller: scroll,
                  padding: EdgeInsets.all(mobile ? 16 : 32),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: page == 4 ? 672 : double.infinity,
                      ),
                      child: col([
                        if (page == 0)
                          ...home()
                        else ...[
                          heading(),
                          space,
                          if (page <= 6)
                            academic()
                          else
                            _Services(
                              key: ValueKey(page),
                              page: page,
                              inbox: inbox,
                              direct: direct,
                              reply: () {
                                select(11);
                                direct = true;
                              },
                            ),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget metric(
    String label,
    String value,
    String hint,
    Color color,
    IconData icon,
  ) => LayoutBuilder(
    builder: (_, c) => panel(
      Stack(
        children: [
          col([
            txt(label.toUpperCase(), 12, muted, FontWeight.w500),
            txt(value, 30, ink, FontWeight.w700),
            txt(hint, 14, muted),
          ]),
          if (c.maxWidth > 175)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white70,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
            ),
        ],
      ),
      color: Color.alphaBlend(color.withValues(alpha: .065), bg),
    ),
  );
  List<Widget> home() {
    final grades = p.getGradesForSemester(latest);
    const actions = [
      (1, 'My Grades', 'View semester results', blue),
      (2, 'GPA Calculator', 'Calculate your GPA', sky),
      (3, 'Past Results', 'Semester history', gold),
      (5, 'Download PDF', 'Export your report', green),
      (8, 'Attendance', 'Track class presence', blue),
      (9, 'Registration', 'Enroll in courses', sky),
    ];
    return [
      Row(
        children: [
          Expanded(
            child: col([
              txt('Welcome back,', 14, muted),
              txt('$name 👋', 30, ink, FontWeight.w700),
            ]),
          ),
          if (MediaQuery.sizeOf(context).width >= 1024) bell(),
          if (MediaQuery.sizeOf(context).width >= 600)
            panel(
              Row(
                children: [
                  const Icon(Icons.school_outlined, color: blue, size: 19),
                  const SizedBox(width: 8),
                  txt('DGRL Portal'),
                ],
              ),
              pad: 12,
            ),
        ],
      ),
      space,
      grid([
        metric(
          'CGPA',
          fmt(p.cgpa),
          'Cumulative',
          blue,
          Icons.workspace_premium_outlined,
        ),
        metric(
          'Current GPA',
          fmt(p.gpaFor(grades)),
          latest,
          sky,
          Icons.trending_up,
        ),
        metric(
          'Semesters',
          '${p.semesters.length}',
          'Completed',
          green,
          Icons.history,
        ),
        metric(
          'Courses',
          '${p.grades.length}',
          'Graded',
          gold,
          Icons.menu_book_outlined,
        ),
      ]),
      space,
      txt('Quick Actions', 18, ink, bold),
      gap,
      grid([
        for (final a in actions)
          panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tileIcon(icons[a.$1], a.$4),
                const SizedBox(height: 12),
                txt(a.$2, 14, ink, bold),
                txt(a.$3, 12, muted),
              ],
            ),
            tap: () => select(a.$1),
          ),
      ]),
      space,
      Row(
        children: [
          Expanded(child: txt('Current Semester', 18, ink, bold)),
          TextButton(
            onPressed: () => select(1),
            child: const Text('View all →'),
          ),
        ],
      ),
      gap,
      panel(
        col([
          Container(
            color: const Color(0xfff2f5fc),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                Expanded(child: txt(latest, 14, blue, bold)),
                txt('${grades.length} graded', 12, muted),
              ],
            ),
          ),
          if (grades.isEmpty)
            const ListTile(title: Text('No results published yet')),
          for (final g in grades) ...[
            const Divider(height: 1, color: line),
            courseRow(g),
          ],
        ]),
        pad: 0,
      ),
    ];
  }

  String title(Grade g) =>
      p.getCourseInfo(g.courseCode)?.courseTitle ?? g.courseCode;
  void detail(Grade g) => open(
    GradeBreakdownScreen(grade: g, course: p.getCourseInfo(g.courseCode)),
  );
  Widget courseRow(Grade g) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    title: txt(title(g), 14, ink, FontWeight.w500),
    subtitle: txt(
      '${g.courseCode} · ${p.getCourseInfo(g.courseCode)?.creditHours ?? "—"} cr',
      12,
      muted,
    ),
    trailing: badge(g.letterGrade),
    onTap: () => detail(g),
  );
  int credits(List<Grade> rows) => rows.fold<int>(
    0,
    (v, g) => v + (p.getCourseInfo(g.courseCode)?.creditHours ?? 0),
  );
  void changeTerm(String v) => setState(() => term = v);
  bool exporting = false;
  Future<void> export(bool print) async {
    if (exporting) return;
    setState(() => exporting = true);
    try {
      final bytes = await transcript(p);
      if (!mounted) return;
      if (showBrowserReport(p, bytes, print)) return;
      if (print) {
        final sent = await Printing.layoutPdf(
          name: 'DGRL-transcript.pdf',
          onLayout: (_) => bytes,
        ).timeout(const Duration(seconds: 15), onTimeout: () => false);
        if (!sent && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Print did not finish. Try downloading the PDF.'),
            ),
          );
        }
      } else {
        final sent = await Printing.sharePdf(
          bytes: bytes,
          filename: 'DGRL-transcript.pdf',
        );
        if (!sent) throw StateError('Download unavailable');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'PDF ready. Check your downloads or sharing options.',
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not export transcript. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Widget heading() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          txt(titles[page], 28, ink, FontWeight.w700),
          txt(subtitles[page], 14, muted),
        ],
      ),
      if (page == 1) filterTerms(),
      if (page == 5)
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            OutlinedButton.icon(
              onPressed: exporting || p.grades.isEmpty
                  ? null
                  : () => export(true),
              icon: const Icon(Icons.print_outlined),
              label: const Text('Print'),
            ),
            FilledButton.icon(
              onPressed: exporting || p.grades.isEmpty
                  ? null
                  : () => export(false),
              icon: const Icon(Icons.file_download_outlined),
              label: const Text('Download PDF'),
            ),
          ],
        ),
    ],
  );
  Widget academic() {
    final rows = p.semesters.contains(term)
        ? p.getGradesForSemester(term)
        : p.grades;
    if (page == 4) return identity();
    if (page == 5) return report();
    if (page == 6) return analytics();
    if (page == 2) return gpaView(rows);
    if (rows.isEmpty) return panel(txt('No results published yet', 14, muted));
    if (page == 1) return grid(rows.map(gradeCard).toList(), count: 2);
    return col([for (final s in p.semesters.reversed) semester(s)]);
  }

  Widget semester(String s) {
    final grades = p.getGradesForSemester(s);
    final avg = p.gpaFor(grades);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: panel(
        col([
          ExpansionTile(
            title: txt(s, 16, ink, bold),
            subtitle: txt(
              '${grades.length} courses · ${credits(grades)} credit hours',
              13,
              muted,
            ),
            trailing: txt('GPA  ${fmt(avg)}', 15, blue, bold),
            initiallyExpanded: page == 5,
            children: grades.map(courseRow).toList(),
          ),
          if (page == 6)
            LinearProgressIndicator(value: ((avg ?? 0) / 4).clamp(0, 1)),
        ]),
        pad: 4,
      ),
    );
  }
}
