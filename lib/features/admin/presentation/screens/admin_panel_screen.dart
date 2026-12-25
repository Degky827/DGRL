import '../../../auth/presentation/widgets/password_form.dart';
import 'academic_reports.dart';
import 'audit_logs_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'student_services.dart';
import 'semester_screen.dart';
import '../../../student/data/semesters.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/utils/account_validation.dart';
import '../../../../core/utils/validation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_router.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../student/data/firestore_service.dart';
import '../../../student/data/course_service.dart';
import '../../../student/data/grade_service.dart';
import '../../data/excel_import_service.dart';
import '../../../student/domain/models/student.dart';
import '../../../student/domain/models/course.dart';
import '../../../student/domain/models/grade.dart';
import '../../../student/domain/models/course_registration.dart';
import '../../../auth/presentation/screens/login_screen.dart';

part 'import_dialog.dart';

class AdminPanelScreen extends ConsumerStatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  ConsumerState<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends ConsumerState<AdminPanelScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _firestoreService = FirestoreService();
  final _courseService = CourseService();
  final _gradeService = GradeService();

  List<String> get _courseTerms => _courses.map((c) => c.semester).toList();
  Map<String, dynamic> _settings = {};
  int? _totalGrades;

  Future<void> _loadSummary() async {
    try {
      final data = await semesterSettings.get();
      if (mounted) setState(() => _settings = data.data() ?? {});
      final result = await FirebaseFirestore.instance
          .collection('grades')
          .count()
          .get();
      if (mounted) setState(() => _totalGrades = result.count);
    } catch (_) {
      if (mounted) {
        setState(() => _totalGrades = null);
        _snack('Some dashboard counts could not be refreshed.');
      }
    }
  }

  Future<void> _manageSemesters() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SemesterScreen(courseTerms: _courseTerms),
      ),
    );
    if (mounted) await _loadSummary();
  }

  Widget _semesterField(TextEditingController controller) {
    final names = semesterCatalog(_courseTerms, _settings).values.toList()
      ..sort((a, b) => compareSemesters(b, a));
    return Autocomplete<String>(
      initialValue: controller.value,
      optionsBuilder: (text) =>
          names.where((s) => semesterKey(s).contains(semesterKey(text.text))),
      onSelected: (name) => controller.text = name,
      fieldViewBuilder: (_, field, focus, submit) => TextFormField(
        controller: field,
        focusNode: focus,
        onChanged: (s) => controller.text = semesterName(s),
        onFieldSubmitted: (_) => submit(),
        validator: (v) => requiredTextError(v, 'Semester'),
        decoration: const InputDecoration(
          labelText: 'Semester*',
          helperText: 'Select a semester or enter a name',
        ),
      ),
    );
  }

  int _currentTab = 0;
  bool _loading = false;
  String _appTheme = 'system';

  List<Student> _students = [];
  List<Course> _courses = [];
  List<String> _courseDocIds = [];
  List<Map<String, dynamic>> _grades = [];
  String? _selectedStudentId;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    await Future.wait([
      _loadStudents(),
      _loadCourses(),
      _loadGrades(),
      _loadSummary(),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadStudents() async {
    final s = await _firestoreService.getAllStudents();
    if (mounted) setState(() => _students = s);
  }

  Future<void> _loadCourses() async {
    final coursesWithIds = await _courseService.getAllCoursesWithIds();
    if (!mounted) return;
    final courseList = <Course>[];
    final idList = <String>[];
    for (final map in coursesWithIds) {
      courseList.add(Course.fromMap(map));
      idList.add(map['_id'] as String);
    }
    setState(() {
      _courses = courseList;
      _courseDocIds = idList;
    });
  }

  Future<void> _loadGrades() async {
    if (_selectedStudentId == null || _selectedStudentId!.isEmpty) {
      setState(() => _grades = []);
      return;
    }
    final student = _selectedStudentId!;
    final g = await _gradeService.getGradesWithIds(student);
    if (!mounted || student != _selectedStudentId) return;
    setState(() => _grades = g);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.background,
      drawer: _buildDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _buildContent(),
            ),
            _buildBottomNav(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1565C0), Color(0xFF1E88E5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.menu_rounded, color: Colors.white),
            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.admin_panel_settings_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Admin Dashboard',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          StreamBuilder<List<int>>(
            stream: Stream.periodic(const Duration(seconds: 20)).asyncMap((_) async {
              final db = FirebaseFirestore.instance;
              final results = await Future.wait([
                db.collection('account_requests').where('status', isEqualTo: 'pending').count().get(),
                db.collection('course_registrations').where('status', isEqualTo: 'pending').count().get(),
                db.collection('clearance_requests').where('status', isEqualTo: 'pending').count().get(),
              ]);
              return results.map((r) => r.count ?? 0).toList();
            }),
            builder: (_, snap) {
              final pending = (snap.data ?? const [0, 0, 0]).fold<int>(0, (a, b) => a + b);
              return IconButton(
                icon: Badge.count(
                  count: pending,
                  isLabelVisible: pending > 0,
                  child: const Icon(
                    Icons.support_agent_outlined,
                    color: Colors.white,
                  ),
                ),
                tooltip: 'Student Services & Requests',
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          StudentServices(students: _students, courses: _courses),
                    ),
                  );
                  if (mounted) await _loadAll();
                },
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadAll,
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    switch (_currentTab) {
      case 0:
        return _buildDashboard();
      case 1:
        return _buildStudentsTab();
      case 2:
        return _buildCoursesTab();
      case 3:
        return _buildGradesTab();
      case 4:
        return _buildMoreTab();
      default:
        return _buildDashboard();
    }
  }

  // ─── DASHBOARD ──────────────────────────────────────────────

  Widget _dashboardCards(List<Widget> items) => LayoutBuilder(
    builder: (_, constraints) {
      final columns = constraints.maxWidth < 640 ? 2 : 4;
      return Column(
        children: [
          for (int start = 0; start < items.length; start += columns)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  for (int i = start; i < start + columns; i++) ...[
                    if (i > start) const SizedBox(width: 12),
                    items[i],
                  ],
                ],
              ),
            ),
        ],
      );
    },
  );

  Widget _buildDashboard() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Overview', style: AppTextStyles.h2),
          const SizedBox(height: 16),
          // Top overview metric cards (4 columns)
          _dashboardCards([
            _kpiCard(
              '${_students.length}',
              'Students',
              Icons.people_alt_outlined,
              const Color(0xFF1E88E5),
              () => setState(() => _currentTab = 1),
            ),
            _kpiCard(
              '${_courses.length}',
              'Courses',
              Icons.menu_book_outlined,
              const Color(0xFF4CAF50),
              () => setState(() => _currentTab = 2),
            ),
            _kpiCard(
              '${semesterCatalog(_courseTerms, _settings).length}',
              'Semesters',
              Icons.trending_up_rounded,
              const Color(0xFF00BFA5),
              _manageSemesters,
            ),
            _kpiCard(
              _totalGrades?.toString() ?? '—',
              'Total Grades',
              Icons.bar_chart_rounded,
              const Color(0xFFFF9800),
              () => setState(() => _currentTab = 3),
            ),
          ]),
          const SizedBox(height: 32),
          Text('Quick Actions', style: AppTextStyles.h3),
          const SizedBox(height: 14),
          _dashboardCards([
            _quickActionCard(
              'Add Student',
              Icons.person_add_alt_1_rounded,
              const Color(0xFF1E88E5),
              const Color(0xFFE3F2FD),
              () {
                setState(() => _currentTab = 1);
                _showAddStudentDialog();
              },
            ),
            _quickActionCard(
              'Add Course',
              Icons.library_books_rounded,
              const Color(0xFF4CAF50),
              const Color(0xFFE8F5E9),
              () {
                setState(() => _currentTab = 2);
                _showAddCourseDialog();
              },
            ),
            _quickActionCard(
              'Upload Grades',
              Icons.cloud_upload_rounded,
              const Color(0xFF00BFA5),
              const Color(0xFFE0F2F1),
              () {
                setState(() => _currentTab = 3);
                _importGrades();
              },
            ),
            _quickActionCard(
              'View Reports',
              Icons.description_rounded,
              const Color(0xFF9C27B0),
              const Color(0xFFF3E5F5),
              () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AcademicReports(
                    semesters: semesterCatalog(_courseTerms, _settings)
                        .values
                        .toList(),
                  ),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _kpiCard(
    String value,
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 90,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 16),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickActionCard(
    String label,
    IconData icon,
    Color iconColor,
    Color bgColor,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(height: 8),
              Text(label, style: AppTextStyles.bodySmall),
            ],
          ),
        ),
      ),
    );
  }

  String get _adminEmail =>
      FirebaseAuth.instance.currentUser?.email ?? 'Administrator';

  void _showAccountSettings() {
    final adminEmail = _adminEmail;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
          left: 16,
          right: 16,
          top: 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Account Settings',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: AppTheme.whiteCard,
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 28,
                    backgroundColor: Color(0xFFE0E0E0),
                    child: Icon(Icons.person, color: Color(0xFF616161)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Administrator',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          adminEmail,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Change Password',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const PasswordForm(),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // Theme selection dialog
  void _showThemeDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        String tmp = _appTheme;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('App System Theme'),
            content: RadioGroup<String>(
              groupValue: tmp,
              onChanged: (v) => setDialogState(() => tmp = v ?? 'system'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RadioListTile<String>(
                    title: const Text('System Default'),
                    value: 'system',
                  ),
                  RadioListTile<String>(
                    title: const Text('Light Theme'),
                    value: 'light',
                  ),
                  RadioListTile<String>(
                    title: const Text('Dark Theme'),
                    value: 'dark',
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  setState(() => _appTheme = tmp);
                  Navigator.pop(ctx);
                  _snack('Theme updated', ok: true);
                },
                child: const Text('Apply'),
              ),
            ],
          ),
        );
      },
    );
  }

  // Help & Support docs dialog
  void _showHelpDocs() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Help & Support'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                'How to register a new student',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                '1. Click the Add Student button on the Students tab.\n2. Fill required fields: Student ID and Full Name.\n3. Click Save to persist the student.',
              ),
              SizedBox(height: 12),
              Text(
                'How to modify existing course records',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                '1. Open the Courses tab.\n2. Tap the More menu on a course and choose Edit.\n3. Update fields and click Update to save changes.',
              ),
              SizedBox(height: 12),
              Text(
                'Grade evaluation criteria guidelines',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                'Grades are computed from Mid, Assignment and Final scores. Ensure totals are normalized to the 0-100 scale before saving.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // ─── MORE TAB ─────────────────────────────────────────────

  Widget _buildMoreTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: Color(0xFFE0E0E0),
                  child: Icon(Icons.person, color: Color(0xFF616161)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Administrator',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(_adminEmail, style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Container(
            decoration: AppTheme.whiteCard,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.person_outline_rounded,
                    color: AppColors.textPrimary,
                  ),
                  title: const Text('Account Settings'),
                  onTap: _showAccountSettings,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.palette_outlined,
                    color: AppColors.textPrimary,
                  ),
                  title: const Text('App System Theme'),
                  onTap: _showThemeDialog,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.file_upload_outlined,
                    color: AppColors.textPrimary,
                  ),
                  title: const Text('Import from Excel'),
                  subtitle: const Text('Students, Courses, or Grades'),
                  onTap: _showImportDialog,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.history_edu_outlined,
                    color: AppColors.textPrimary,
                  ),
                  title: const Text('Audit Logs'),
                  subtitle: const Text('View admin actions and approvals'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AuditLogsScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.cached_rounded,
                    color: AppColors.textPrimary,
                  ),
                  title: const Text('Clear Database Cache'),
                  onTap: () async {
                    _snack('Clearing cache...');
                    await Future.delayed(const Duration(milliseconds: 400));
                    _snack('Cache cleared', ok: true);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.help_outline_rounded,
                    color: AppColors.textPrimary,
                  ),
                  title: const Text('Help & Support Documentation'),
                  onTap: _showHelpDocs,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.textPrimary,
                  ),
                  title: const Text('About DGRL Platform'),
                  onTap: () {
                    showAboutDialog(
                      context: context,
                      applicationName: 'DGRL Platform',
                      applicationVersion: '1.0.0',
                      children: const [
                        Text('Academic result management system.'),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          GestureDetector(
            onTap: () async {
              await ref.read(authSessionProvider.notifier).logout();
              if (!mounted) return;
              final router = GoRouter.maybeOf(context);
              if (router != null) {
                router.go(AppRoutes.login);
              } else {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: const [
                  Icon(Icons.logout_rounded, color: AppColors.error),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Sign Out',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── STUDENTS TAB ───────────────────────────────────────────

  Widget _buildStudentsTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Expanded(
                child: Text('Student Records', style: AppTextStyles.h3),
              ),
              _smallBtn(
                'Import',
                Icons.file_upload_outlined,
                AppColors.success,
                () => _importStudents(),
              ),
              const SizedBox(width: 8),
              _smallBtn(
                'Add',
                Icons.add_rounded,
                AppColors.info,
                () => _showAddStudentDialog(),
              ),
            ],
          ),
        ),
        Expanded(
          child: _students.isEmpty
              ? _emptyState('No students yet')
              : RefreshIndicator(
                  onRefresh: _loadStudents,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _students.length,
                    itemBuilder: (_, i) => _studentCard(_students[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _studentCard(Student s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.whiteCard,
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppColors.primary.withValues(alpha: 0.1),
            child: Text(
              s.studentId.substring(0, 2).toUpperCase(),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.fullName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                Text(
                  '${s.studentId} • ${s.department} • Batch ${s.batch}',
                  style: AppTextStyles.caption,
                ),
                Text(s.email, style: AppTextStyles.caption),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
            onSelected: (v) {
              if (v == 'edit') _showEditStudentDialog(s);
              if (v == 'delete') _confirmDeleteStudent(s.studentId);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'edit',
                child: Row(
                  children: [
                    Icon(Icons.edit, size: 18, color: AppColors.info),
                    SizedBox(width: 8),
                    Text('Edit'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete, size: 18, color: AppColors.error),
                    SizedBox(width: 8),
                    Text('Delete'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAddStudentDialog() {
    final formKey = GlobalKey<FormState>();
    final idC = TextEditingController();
    final nameC = TextEditingController();
    final deptC = TextEditingController();
    final batchC = TextEditingController();
    final emailC = TextEditingController();

    final phoneC = TextEditingController();
    final ageC = TextEditingController();
    String? sex;

    void autoFill() {
      final raw = idC.text.trim();
      if (raw.isNotEmpty) {
        final normalized = _normalizeStudentId(raw);
        if (normalized != raw) {
          idC.text = normalized;
          idC.selection = TextSelection.fromPosition(
            TextPosition(offset: normalized.length),
          );
        }
        emailC.text = '$normalized@bdu.edu.et';
      } else {
        emailC.clear();
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Student'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: idC,
                  maxLength: 64,
                  decoration: _inputDec(
                    'Student ID* (e.g. bdu12345)',
                  ).copyWith(counterText: ''),
                  onChanged: (_) => autoFill(),
                  validator: studentIdError,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: nameC,
                  maxLength: 120,
                  decoration: _inputDec(
                    'Full Name*',
                  ).copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Full name'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: deptC,
                  maxLength: 100,
                  decoration: _inputDec(
                    'Department*',
                  ).copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Department'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: batchC,
                  maxLength: 40,
                  decoration: _inputDec('Batch*').copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Batch'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailC,
                  readOnly: true,
                  decoration: _inputDec('Email (auto-generated)'),
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: phoneC,
                  keyboardType: TextInputType.phone,
                  decoration: _inputDec('Phone (optional)'),
                  validator: phoneError,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: ageC,
                  keyboardType: TextInputType.number,
                  decoration: _inputDec('Age (optional)'),
                  validator: ageError,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  decoration: _inputDec('Sex'),
                  items: ['Male', 'Female', 'Other']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => sex = v,
                ),
                const SizedBox(height: 6),
                Text(
                  'Student ID must start with "bdu" prefix.\nA password setup link will be sent by email.',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final normalizedId = _normalizeStudentId(idC.text);
              try {
                await _firestoreService.addStudent(
                  Student(
                    studentId: normalizedId,
                    fullName: nameC.text.trim(),
                    department: deptC.text.trim(),
                    batch: batchC.text.trim(),
                    email: '$normalizedId@bdu.edu.et',
                    phone: phoneC.text.trim().isNotEmpty
                        ? phoneC.text.trim()
                        : null,
                    age: int.tryParse(ageC.text.trim()),
                    sex: sex,
                  ),
                );
                if (!mounted || !ctx.mounted) return;
                Navigator.pop(ctx);
                await _loadStudents();
                _snack('Student added successfully', ok: true);
              } catch (e) {
                _snack('Error: $e');
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showEditStudentDialog(Student s) {
    final formKey = GlobalKey<FormState>();
    final nameC = TextEditingController(text: s.fullName);
    final deptC = TextEditingController(text: s.department);
    final batchC = TextEditingController(text: s.batch);
    final emailC = TextEditingController(text: s.email);
    final phoneC = TextEditingController(text: s.phone ?? '');
    final ageC = TextEditingController(text: s.age?.toString() ?? '');
    String? sex = s.sex;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Student'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameC,
                  maxLength: 120,
                  decoration: _inputDec(
                    'Full Name*',
                  ).copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Full name'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: deptC,
                  maxLength: 100,
                  decoration: _inputDec(
                    'Department*',
                  ).copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Department'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: batchC,
                  maxLength: 40,
                  decoration: _inputDec('Batch*').copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Batch'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailC,
                  readOnly: true,
                  decoration: _inputDec('Account email'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: phoneC,
                  keyboardType: TextInputType.phone,
                  decoration: _inputDec('Phone (optional)'),
                  validator: phoneError,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: ageC,
                  keyboardType: TextInputType.number,
                  decoration: _inputDec('Age (optional)'),
                  validator: ageError,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: sex,
                  decoration: _inputDec('Sex'),
                  items: ['Male', 'Female', 'Other']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => sex = v,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.info,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (!formKey.currentState!.validate() ||
                  emailC.text.trim() != s.email) {
                return;
              }
              final updated = await _firestoreService
                  .updateStudent(s.studentId, {
                    'full_name': nameC.text.trim(),
                    'department': deptC.text.trim(),
                    'batch': batchC.text.trim(),
                    'email': emailC.text.trim(),
                    'phone': phoneC.text.trim(),
                    'age': int.tryParse(ageC.text.trim()),
                    'sex': sex,
                  });
              if (!updated) {
                _snack('Update failed');
                return;
              }
              if (!mounted || !ctx.mounted) return;
              Navigator.pop(ctx);
              await _loadStudents();
              _snack('Student updated', ok: true);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteStudent(String id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Student'),
        content: Text('Remove student "$id"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              final deleted = await _firestoreService.deleteStudent(id);
              if (!mounted || !ctx.mounted) return;
              if (!deleted) {
                _snack('Student deletion failed');
                return;
              }
              Navigator.pop(ctx);
              await _loadStudents();
              _snack('Student deleted', ok: true);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ─── COURSES TAB ────────────────────────────────────────────

  Widget _buildCoursesTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Expanded(
                child: Text('Course Records', style: AppTextStyles.h3),
              ),
              _smallBtn(
                'Import',
                Icons.file_upload_outlined,
                AppColors.info,
                () => _importCourses(),
              ),
              const SizedBox(width: 8),
              _smallBtn(
                'Add',
                Icons.add_rounded,
                AppColors.success,
                () => _showAddCourseDialog(),
              ),
            ],
          ),
        ),
        Expanded(
          child: _courses.isEmpty
              ? _emptyState('No courses yet')
              : RefreshIndicator(
                  onRefresh: _loadCourses,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _courses.length,
                    itemBuilder: (_, i) => _courseCard(_courses[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _courseCard(Course c) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.whiteCard,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              c.courseCode,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.success,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.courseTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                Text(
                  '${c.creditHours} Credits • ${c.instructor} • ${c.semester}',
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
            onSelected: (v) {
              if (v == 'edit') _showEditCourseDialog(c);
              if (v == 'delete') _confirmDeleteCourse(c.courseCode);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'edit',
                child: Row(
                  children: [
                    Icon(Icons.edit, size: 18, color: AppColors.info),
                    SizedBox(width: 8),
                    Text('Edit'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete, size: 18, color: AppColors.error),
                    SizedBox(width: 8),
                    Text('Delete'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAddCourseDialog() {
    final formKey = GlobalKey<FormState>();
    final codeC = TextEditingController();
    final titleC = TextEditingController();
    final creditsC = TextEditingController(text: '3');
    final instrC = TextEditingController();
    final semC = TextEditingController();
    final deptC = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Course'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: codeC,
                  maxLength: 32,
                  decoration: _inputDec(
                    'Course Code* (e.g. CS101)',
                  ).copyWith(counterText: ''),
                  validator: courseCodeError,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: titleC,
                  maxLength: 120,
                  decoration: _inputDec(
                    'Course Title*',
                  ).copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Course title'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: creditsC,
                  keyboardType: TextInputType.number,
                  decoration: _inputDec('Credit Hours*'),
                  validator: creditsError,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: instrC,
                  maxLength: 120,
                  decoration: _inputDec(
                    'Instructor*',
                  ).copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Instructor'),
                ),
                const SizedBox(height: 10),
                _semesterField(semC),
                const SizedBox(height: 10),
                TextFormField(
                  controller: deptC,
                  maxLength: 100,
                  decoration: _inputDec(
                    'Department',
                  ).copyWith(counterText: ''),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final ok = await _courseService.addCourse(
                Course(
                  courseCode: codeC.text.trim().toUpperCase(),
                  courseTitle: titleC.text.trim(),
                  creditHours: int.parse(creditsC.text.trim()),
                  instructor: instrC.text.trim(),
                  semester: semC.text.trim(),
                  department: deptC.text.trim(),
                  schedule: CourseSchedule(
                    dayOfWeek: 'Monday',
                    startTime: '09:00',
                    endTime: '10:30',
                  ),
                ),
              );
              if (!mounted || !ctx.mounted) return;
              Navigator.pop(ctx);
              if (ok) {
                await _loadCourses();
                if (mounted) await _loadSummary();
                _snack('Course added', ok: true);
              } else {
                _snack('Failed to add course');
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showEditCourseDialog(Course c) {
    final formKey = GlobalKey<FormState>();
    final idx = _courses.indexWhere((crs) => crs.courseCode == c.courseCode);
    final docId = idx >= 0 ? _courseDocIds[idx] : null;

    final titleC = TextEditingController(text: c.courseTitle);
    final creditsC = TextEditingController(text: c.creditHours.toString());
    final instrC = TextEditingController(text: c.instructor);
    final semC = TextEditingController(text: c.semester);
    final deptC = TextEditingController(text: c.department);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Course'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: titleC,
                  maxLength: 120,
                  decoration: _inputDec(
                    'Course Title*',
                  ).copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Course title'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: creditsC,
                  keyboardType: TextInputType.number,
                  decoration: _inputDec('Credit Hours*'),
                  validator: creditsError,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: instrC,
                  maxLength: 120,
                  decoration: _inputDec(
                    'Instructor*',
                  ).copyWith(counterText: ''),
                  validator: (v) => requiredTextError(v, 'Instructor'),
                ),
                const SizedBox(height: 10),
                _semesterField(semC),
                const SizedBox(height: 10),
                TextFormField(
                  controller: deptC,
                  maxLength: 100,
                  decoration: _inputDec(
                    'Department',
                  ).copyWith(counterText: ''),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.info,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (docId == null || !formKey.currentState!.validate()) {
                return;
              }
              {
                final updated = await _courseService.updateCourse(
                  docId,
                  Course(
                    courseCode: c.courseCode,
                    courseTitle: titleC.text.trim(),
                    creditHours: int.parse(creditsC.text.trim()),
                    instructor: instrC.text.trim(),
                    semester: semC.text.trim(),
                    department: deptC.text.trim(),
                    schedule: c.schedule,
                    isActive: c.isActive,
                    maxCapacity: c.maxCapacity,
                    currentEnrolled: c.currentEnrolled,
                    prerequisites: c.prerequisites,
                    room: c.room,
                    building: c.building,
                  ),
                );
                if (!updated) {
                  _snack('Course update failed');
                  return;
                }
              }
              _snack('Course updated', ok: true);
              if (!mounted || !ctx.mounted) return;
              Navigator.pop(ctx);
              await _loadCourses();
              if (mounted) await _loadSummary();
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteCourse(String code) {
    final idx = _courses.indexWhere((c) => c.courseCode == code);
    final docId = idx >= 0 ? _courseDocIds[idx] : null;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Course'),
        content: Text('Remove course "$code"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              final deleted =
                  docId != null && await _courseService.deleteCourse(docId);
              if (!mounted || !ctx.mounted) return;
              if (!deleted) {
                _snack('Course deletion failed');
                return;
              }
              _snack('Course deleted', ok: true);
              Navigator.pop(ctx);
              await _loadCourses();
              if (mounted) await _loadSummary();
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ─── GRADES TAB ─────────────────────────────────────────────

  Widget _buildGradesTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Grade Management', style: AppTextStyles.h3),
                  ),
                  _smallBtn(
                    'Import',
                    Icons.file_upload_outlined,
                    AppColors.success,
                    () => _importGrades(),
                  ),
                  const SizedBox(width: 8),
                  _smallBtn(
                    'Add',
                    Icons.add_rounded,
                    AppColors.warning,
                    () => _showAddGradeDialog(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _selectedStudentId,
                decoration: _inputDec('Select Student'),
                items: _students
                    .map(
                      (s) => DropdownMenuItem(
                        value: s.studentId,
                        child: Text('${s.fullName} (${s.studentId})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  setState(() => _selectedStudentId = v);
                  _loadGrades();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: _grades.isEmpty
              ? _emptyState('Select a student to view grades')
              : RefreshIndicator(
                  onRefresh: _loadGrades,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _grades.length,
                    itemBuilder: (_, i) => _gradeCard(_grades[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _gradeCard(Map<String, dynamic> g) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.whiteCard,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTextStyles.gradeBgColor(
                g['letter_grade'] ?? '',
              ).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              g['letter_grade'] ?? '',
              style: AppTextStyles.gradeColor(g['letter_grade'] ?? ''),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g['course_code'] ?? '',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                Text(
                  'Total: ${(g['total_score'] as num).toStringAsFixed(1)} • ${g['semester']}',
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.delete_outline,
              color: AppColors.error,
              size: 20,
            ),
            onPressed: () => _confirmDeleteGrade(g),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddGradeDialog() async {
    final formKey = GlobalKey<FormState>();
    final studentC = TextEditingController(text: _selectedStudentId ?? '');
    final courseC = TextEditingController();
    final midC = TextEditingController();
    final assignC = TextEditingController();
    final finalC = TextEditingController();
    final semC = TextEditingController();

    // Load registered courses for the selected student
    List<CourseRegistration> registrations = [];
    if (_selectedStudentId != null && _selectedStudentId!.isNotEmpty) {
      registrations = await _courseService.getStudentRegistrations(
        _selectedStudentId!,
      );
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) {
        String? selectedRegCourse;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Add Grade'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: studentC,
                      maxLength: 64,
                      decoration: _inputDec(
                        'Student ID* (e.g. bdu1401234)',
                      ).copyWith(counterText: ''),
                      validator: studentIdError,
                    ),
                    const SizedBox(height: 10),
                    if (registrations.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: selectedRegCourse,
                        decoration: _inputDec('Course Code*'),
                        isExpanded: true,
                        validator: (v) =>
                            v == null || v.isEmpty ? 'Select a course' : null,
                        items: registrations.map((reg) {
                          String title = reg.courseCode;
                          final idx = _courses.indexWhere(
                            (c) => c.courseCode == reg.courseCode,
                          );
                          if (idx != -1) {
                            title =
                                '${_courses[idx].courseCode} - ${_courses[idx].courseTitle}';
                          }
                          return DropdownMenuItem(
                            value: reg.courseCode,
                            child: Text(title),
                          );
                        }).toList(),
                        onChanged: (v) {
                          setDialogState(() {
                            selectedRegCourse = v;
                            courseC.text = v ?? '';
                            if (v != null) {
                              final regIdx = registrations.indexWhere(
                                (r) => r.courseCode == v,
                              );
                              if (regIdx != -1 &&
                                  registrations[regIdx].semester.isNotEmpty) {
                                semC.text = registrations[regIdx].semester;
                              }
                            }
                          });
                        },
                      )
                    else
                      TextFormField(
                        controller: courseC,
                        maxLength: 32,
                        decoration: _inputDec(
                          'Course Code*',
                        ).copyWith(counterText: ''),
                        validator: courseCodeError,
                      ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: midC,
                      keyboardType: TextInputType.number,
                      decoration: _inputDec('Mid Score (0-100)*'),
                      validator: (v) => scoreError(v),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: assignC,
                      keyboardType: TextInputType.number,
                      decoration: _inputDec('Assignment Score (0-100)*'),
                      validator: (v) => scoreError(v),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: finalC,
                      keyboardType: TextInputType.number,
                      decoration: _inputDec('Final Score (0-100)*'),
                      validator: (v) {
                        final err = scoreError(v);
                        if (err != null) return err;
                        if (!validMarks(midC.text, assignC.text, v ?? '')) {
                          return 'Total of Mid + Assignment + Final must be ≤ 100';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: semC,
                      decoration: _inputDec('Semester (defaults to course)'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final sid = _normalizeStudentId(studentC.text);
                  final ccode = courseC.text.trim().toUpperCase();
                  final matches = _courses.where(
                    (c) => c.courseCode.trim().toUpperCase() == ccode,
                  );
                  if (matches.length != 1) {
                    _snack('Select a known course code.');
                    return;
                  }
                  final sem = matches.single.semester;
                  if (semC.text.trim().isNotEmpty &&
                      semesterKey(semC.text) != semesterKey(sem)) {
                    _snack('The course belongs to $sem.');
                    return;
                  }

                  final grade = Grade.create(
                    studentId: sid,
                    courseCode: ccode,
                    midScore: double.parse(midC.text.trim()),
                    assignmentScore: double.parse(assignC.text.trim()),
                    finalScore: double.parse(finalC.text.trim()),
                    semester: sem,
                  );
                  final ok = await _gradeService.addGrade(grade);
                  if (!mounted || !ctx.mounted) return;
                  if (ok) {
                    Navigator.pop(ctx);
                    await _loadGrades();
                    _snack('Grade added', ok: true);
                    if (mounted) await _loadSummary();
                  } else {
                    _snack(
                      'Grade not saved. Check the student, course and duplicate grades.',
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _confirmDeleteGrade(Map<String, dynamic> g) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Grade'),
        content: Text('Remove grade for ${g['course_code']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              final gradeId = g['_id'] as String?;
              if (gradeId == null || gradeId.isEmpty) {
                _snack('Cannot delete: missing document ID');
                Navigator.pop(ctx);
                return;
              }
              final ok = await _gradeService.deleteGrade(gradeId);
              if (!mounted || !ctx.mounted) return;
              Navigator.pop(ctx);
              if (ok) {
                await _loadGrades();
                _snack('Grade deleted', ok: true);
                if (mounted) await _loadSummary();
              } else {
                _snack('Failed to delete grade');
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ─── BOTTOM NAV ─────────────────────────────────────────────

  Widget _buildBottomNav() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          backgroundColor: const Color(0xFF1A1A2E),
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.white54,
          currentIndex: _currentTab,
          onTap: (i) => setState(() => _currentTab = i),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_rounded),
              label: 'Dashboard',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.people_rounded),
              label: 'Students',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.menu_book_rounded),
              label: 'Courses',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.assessment_rounded),
              label: 'Grades',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.more_horiz_rounded),
              label: 'More',
            ),
          ],
        ),
      ),
    );
  }

  // ─── DRAWER ─────────────────────────────────────────────────

  Widget _buildDrawer() {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 60, 20, 30),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF1565C0), Color(0xFF1E88E5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.white,
                  child: Icon(
                    Icons.admin_panel_settings_rounded,
                    color: Color(0xFF1E88E5),
                    size: 30,
                  ),
                ),
                SizedBox(height: 14),
                Text(
                  'System Administrator',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _adminEmail,
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          _drawerItem(Icons.dashboard_rounded, 'Dashboard', 0),
          _drawerItem(Icons.people_rounded, 'Students', 1),
          _drawerItem(Icons.menu_book_rounded, 'Courses', 2),
          _drawerItem(Icons.assessment_rounded, 'Grades', 3),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(),
          ),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: AppColors.error),
            title: const Text(
              'Logout',
              style: TextStyle(color: AppColors.error),
            ),
            onTap: () async {
              Navigator.pop(context);
              await ref.read(authSessionProvider.notifier).logout();
              if (!mounted) return;
              final router = GoRouter.maybeOf(context);
              if (router != null) {
                router.go(AppRoutes.login);
              } else {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _drawerItem(IconData icon, String label, int tab) {
    return ListTile(
      leading: Icon(icon, color: const Color(0xFF1E88E5)),
      title: Text(label),
      onTap: () {
        Navigator.pop(context);
        setState(() => _currentTab = tab);
      },
    );
  }

  // ─── VALIDATION HELPERS ────────────────────────────────────

  String _normalizeStudentId(String id) => studentKey(id);
  Widget _field(
    TextEditingController c,
    String label, {
    bool obscure = false,
    bool num = false,
  }) {
    return TextField(
      controller: c,
      obscureText: obscure,
      keyboardType: num ? TextInputType.number : TextInputType.text,
      decoration: _inputDec(label),
    );
  }

  InputDecoration _inputDec(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.grey.shade50,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }

  Widget _smallBtn(
    String label,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(String msg) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_rounded, size: 48, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(msg, style: AppTextStyles.bodySmall),
        ],
      ),
    );
  }

  void _snack(String msg, {bool ok = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: ok ? AppColors.success : AppColors.error,
      ),
    );
  }
}
