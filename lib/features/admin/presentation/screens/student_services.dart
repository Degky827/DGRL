import '../../../student/data/student_activity.dart';
import '../../../student/data/firestore_service.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../student/domain/models/course.dart';
import '../../../student/domain/models/student.dart';

class StudentServices extends StatefulWidget {
  final List<Student> students;
  final List<Course> courses;
  const StudentServices({
    super.key,
    required this.students,
    required this.courses,
  });
  @override
  State<StudentServices> createState() => _StudentServicesState();
}

class _StudentServicesState extends State<StudentServices> {
  final db = FirebaseFirestore.instance;
  static const feeds = {
    'account_requests': 'Account Requests',
    'course_registrations': 'Registration',
    'clearance_requests': 'Clearance',
    'direct_messages': 'Messages',
    'academic_events': 'Calendar',
    'attendance': 'Attendance',
    'announcements': 'Announcements',
    'clearance_requirements': 'Requirements',
    'conversations': 'Study groups & direct chats',
  };
  String feed = feeds.keys.first;
  bool busy = false;
  Future<void> perform(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Saved')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError
                  ? e.message
                  : 'Could not save. Check access and connection.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> decideAccountRequest(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    bool approve,
  ) async {
    final data = doc.data();
    String note = '';
    bool createNow = approve;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(
            approve ? 'Approve account request?' : 'Decline account request?',
          ),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${data["full_name"] ?? ""} (${data["student_id"] ?? ""})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text('Email: ${data["email"] ?? ""}'),
              if ((data['department'] ?? '').toString().isNotEmpty)
                Text('Department: ${data["department"]}'),
              if ((data['batch'] ?? '').toString().isNotEmpty)
                Text('Batch: ${data["batch"]}'),
              if ((data['phone'] ?? '').toString().isNotEmpty)
                Text('Phone: ${data["phone"]}'),
              if ((data['message'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Note: ${data["message"]}'),
              ],
              if (approve) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: createNow,
                  onChanged: (v) => setDlg(() => createNow = v ?? true),
                  title: const Text('Create student account now'),
                  subtitle: const Text(
                    'Creates Auth login & sends password setup email',
                  ),
                ),
              ],
              TextField(
                maxLength: 500,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Admin note (optional)',
                ),
                onChanged: (v) => note = v.trim(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
    if (confirm != true || !mounted) return;
    await perform(() async {
      if (approve && createNow) {
        final student = Student.fromMap({
          'student_id': data['student_id'] ?? '',
          'full_name': data['full_name'] ?? '',
          'department': data['department'] ?? '',
          'batch': data['batch'] ?? '',
          'phone': (data['phone'] ?? '').toString().isEmpty
              ? null
              : data['phone'],
          'email': '${data['student_id']}@bdu.edu.et',
        });
        await FirestoreService().addStudent(student);
      }
      await FirestoreService().reviewAccountRequest(
        docRef: doc.reference,
        approve: approve,
        note: note,
      );
    });
  }

  Future<void> decide(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    bool approve,
  ) async {
    final data = doc.data();
    final registration = doc.reference.parent.id == 'course_registrations';
    String note = '';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(approve ? 'Approve request?' : 'Decline request?'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${data["student_id"]} · ${data["course_code"] ?? data["department"]} · ${data["semester"] ?? ""}',
            ),
            if (!registration) ...[
              Text(data['title'] ?? ''),
              TextField(
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Note for student (optional)',
                ),
                onChanged: (v) => note = v.trim(),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await perform(() async {
      if (registration && approve) {
        await FirestoreService().register(
          data['course_code'],
          data['semester'],
          request: doc.id,
        );
        return;
      }
      await db.runTransaction((tx) async {
        final current = await tx.get(doc.reference);
        if (current.data()?['status'] != 'pending') {
          throw StateError('This request has already been reviewed.');
        }
        if (!registration) {
          final request = current.data()!;
          final status = approve ? 'approved' : 'declined';
          final ref = db.collection('notifications').doc();
          tx.set(ref, {
            'id': ref.id,
            'userId': request['student_id'],
            'isRead': false,
            'type': 'clearance',
            'timestamp': FieldValue.serverTimestamp(),
            'title': 'Clearance $status · ${request["department"]}',
            'message': [
              request['title'],
              if (note.isNotEmpty) note,
            ].join(' · '),
          });
        }
        tx.update(doc.reference, {
          if (note.isNotEmpty) 'reviewNote': note,
          'status': approve ? 'approved' : 'declined',
          'reviewed': FieldValue.serverTimestamp(),
          if (registration) ...{
            'is_active': approve,
            'registration_date': DateTime.now().toIso8601String(),
          },
        });
      });
    });
  }

  Future<void> correctAttendance(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final data = doc.data();
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Correct attendance'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              '${data["student_id"]} · ${data["course_code"]} · ${data["date"]}\nRecorded as ${data["status"]}',
            ),
          ),
          for (final status in AttendanceSummary.statuses)
            if (status != data['status'])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, status),
                child: Text('Change to $status'),
              ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (next == null || !mounted) return;
    await perform(() async {
      await db.runTransaction((tx) async {
        final current = (await tx.get(doc.reference)).data();
        if (current == null ||
            current['status'] != data['status'] ||
            current['date'] != data['date'] ||
            current['student_id'] != data['student_id'] ||
            current['course_code'] != data['course_code']) {
          throw StateError('This entry changed. Check the current record.');
        }
        tx.update(doc.reference, {
          'status': next,
          'corrected': FieldValue.serverTimestamp(),
        });
      });
    });
  }

  Future<void> compose({String? recipient}) async {
    final target = feed;
    final direct = target == 'direct_messages';
    final attendance = target == 'attendance',
        event = target == 'academic_events',
        chat = target == 'conversations';
    final form = GlobalKey<FormState>();
    String title = '',
        body = '',
        type = attendance ? 'Present' : 'Exam',
        course = '',
        student = recipient ?? '';
    DateTime date = DateTime.now();
    final members = <String>{};
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          scrollable: true,
          title: Text(
            recipient == null ? feeds[target]! : 'Reply to $recipient',
          ),
          content: SizedBox(
            width: 440,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (attendance || (direct && recipient == null)) ...[
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Student'),
                      items: [
                        for (final s in widget.students)
                          DropdownMenuItem(
                            value: s.studentId,
                            child: Text(
                              '${s.studentId} · ${s.fullName}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => student = v ?? '',
                      validator: (v) => v == null ? 'Select a student' : null,
                    ),
                    if (attendance)
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Course'),
                        items: [
                          for (final c
                              in widget.courses
                                  .map((c) => c.courseCode)
                                  .toSet())
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (v) => course = v ?? '',
                        validator: (v) => v == null ? 'Select a course' : null,
                      ),
                  ] else if (recipient == null)
                    TextFormField(
                      decoration: InputDecoration(
                        labelText: chat ? 'Conversation name' : 'Title',
                      ),
                      maxLength: 120,
                      onChanged: (v) => title = v.trim(),
                      validator: (_) => title.isEmpty ? 'Enter a title' : null,
                    ),
                  if (chat) ...[
                    const Text(
                      'Choose two students for a direct chat or more for a study group.',
                    ),
                    for (final s in widget.students.where(
                      (s) => s.uid?.isNotEmpty == true,
                    ))
                      CheckboxListTile(
                        title: Text('${s.studentId} · ${s.fullName}'),
                        value: members.contains(s.uid),
                        onChanged: (v) => refresh(() {
                          if (v == true) {
                            members.add(s.uid!);
                          } else {
                            members.remove(s.uid);
                          }
                        }),
                      ),
                  ],
                  if (event || attendance) ...[
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      items: [
                        for (final x
                            in attendance
                                ? AttendanceSummary.statuses
                                : [
                                    'Exam',
                                    'Deadline',
                                    'Holiday',
                                    'Registration',
                                    'Result',
                                    'Event',
                                  ])
                          DropdownMenuItem(value: x, child: Text(x)),
                      ],
                      onChanged: (v) => type = v!,
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.calendar_month),
                      onPressed: () async {
                        final next = await showDatePicker(
                          context: ctx,
                          initialDate: date,
                          firstDate: DateTime(2000),
                          lastDate: attendance
                              ? DateTime.now()
                              : DateTime(2200, 12, 31),
                        );
                        if (next != null && ctx.mounted) {
                          refresh(() => date = next);
                        }
                      },
                      label: Text(date.toIso8601String().split('T').first),
                    ),
                  ],
                  if (!attendance && !chat)
                    TextFormField(
                      maxLength: 2000,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Message'),
                      onChanged: (v) => body = v.trim(),
                      validator: (_) => body.isEmpty ? 'Enter a message' : null,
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
            FilledButton(
              onPressed: chat && members.length < 2
                  ? null
                  : () {
                      if (form.currentState!.validate()) {
                        Navigator.pop(ctx, true);
                      }
                    },
              child: Text(recipient == null ? 'Save' : 'Send'),
            ),
          ],
        ),
      ),
    );
    if (result != true || !mounted) return;
    final stamp = date.toIso8601String().split('T').first;
    await perform(() async {
      final ref = db
          .collection(target)
          .doc(
            attendance
                ? Uri.encodeComponent('${student}_${course}_$stamp')
                : null,
          );
      final fields = <String, dynamic>{
        'created': FieldValue.serverTimestamp(),
        if (title.isNotEmpty) 'title': title,
        if (body.isNotEmpty) 'message': body,
        if (student.isNotEmpty) 'student_id': student,
        if (direct) 'title': 'Administration',
        if (event || attendance) 'date': stamp,
        if (event) 'type': type,
        if (attendance) ...{'course_code': course, 'status': type},
        if (chat) 'members': members.toList(),
      };
      if (!attendance) {
        await ref.set(fields);
        return;
      }
      if (stamp.compareTo(dayKey(DateTime.now())) > 0) {
        throw StateError('Choose today or a past date.');
      }
      final inserted = await db.runTransaction<bool>((tx) async {
        if ((await tx.get(ref)).exists) return false;
        tx.set(ref, fields);
        return true;
      });
      if (!inserted) {
        throw StateError(
          'Attendance already recorded. Use Correct attendance to change it.',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Student services')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    for (final e in feeds.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(e.value),
                          selected: feed == e.key,
                          onSelected: busy
                              ? null
                              : (_) => setState(() => feed = e.key),
                        ),
                      ),
                  ],
                ),
              ),
              if (busy) const LinearProgressIndicator(),
              if (!const {
                'account_requests',
                'course_registrations',
                'clearance_requests',
              }.contains(feed))
                FilledButton.icon(
                  onPressed: busy ? null : () => compose(),
                  icon: const Icon(Icons.add),
                  label: Text(
                    feed == 'direct_messages'
                        ? 'New message'
                        : 'Add · ${feeds[feed]}',
                  ),
                ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  key: ValueKey(feed),
                  stream: db
                      .collection(feed)
                      .orderBy('created', descending: true)
                      .snapshots(),
                  builder: (_, snap) {
                    if (snap.hasError) {
                      return const Center(
                        child: Text('Unable to load records'),
                      );
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final list = snap.data!.docs;
                    if (list.isEmpty) {
                      return const Center(child: Text('No records yet'));
                    }
                    return ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final doc = list[i], d = doc.data();
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  [
                                    d['full_name'],
                                    d['student_id'],
                                    d['title'],
                                    d['department'],
                                    d['course_code'],
                                    d['semester'],
                                    d['date'],
                                    d['status'],
                                  ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · '),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (feed == 'account_requests') ...[
                                  if ((d['email'] ?? '').toString().isNotEmpty)
                                    Text('Email: ${d["email"]}'),
                                  if ((d['batch'] ?? '').toString().isNotEmpty)
                                    Text('Batch: ${d["batch"]}'),
                                  if ((d['phone'] ?? '').toString().isNotEmpty)
                                    Text('Phone: ${d["phone"]}'),
                                ],
                                if (d['message'] != null &&
                                    d['message'].toString().trim().isNotEmpty)
                                  Text(d['message']),
                                if (d['reviewNote'] != null)
                                  Text('Reviewer note: ${d["reviewNote"]}'),
                                if (feed == 'attendance')
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => correctAttendance(doc),
                                    child: const Text('Correct attendance'),
                                  ),
                                if (d['status'] == 'pending' &&
                                    const {
                                      'account_requests',
                                      'course_registrations',
                                      'clearance_requests',
                                    }.contains(feed))
                                  Wrap(
                                    children: [
                                      TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => feed == 'account_requests'
                                                  ? decideAccountRequest(
                                                      doc,
                                                      true,
                                                    )
                                                  : decide(doc, true),
                                        child: const Text('Approve'),
                                      ),
                                      TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => feed == 'account_requests'
                                                  ? decideAccountRequest(
                                                      doc,
                                                      false,
                                                    )
                                                  : decide(doc, false),
                                        child: const Text('Decline'),
                                      ),
                                    ],
                                  ),
                                if (feed == 'direct_messages' &&
                                    d['title'] != 'Administration')
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => compose(
                                            recipient: d['student_id'],
                                          ),
                                    child: const Text('Reply'),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
