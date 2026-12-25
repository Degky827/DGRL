part of 'dashboard_screen.dart';

class _Services extends ConsumerStatefulWidget {
  final int page;
  final StudentInbox? inbox;
  final bool direct;
  final VoidCallback reply;
  const _Services({
    super.key,
    required this.page,
    required this.inbox,
    required this.direct,
    required this.reply,
  });
  @override
  ConsumerState<_Services> createState() => _ServiceState();
}

class _ServiceState extends ConsumerState<_Services> {
  String filter = '', course = '', channel = '', search = '';
  String selectedTitle = '', source = '';
  final hidden = <String>{};
  String alertKey(Grade g) =>
      '${g.semester}|${g.courseCode}|${g.totalScore}|${g.letterGrade}';
  @override
  void initState() {
    super.initState();
    if (widget.direct) {
      source = 'direct_messages';
      selectedTitle = 'Administration';
    }
    if (widget.page == 12) loadHidden();
  }

  Future<void> loadHidden() async {
    final key = 'dismissed.$id';
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => hidden.addAll(prefs.getStringList(key) ?? []));
  }

  Future<void> dismiss(Iterable<Grade> rows) async {
    final key = 'dismissed.$id';
    final keys = rows.map(alertKey).toList();
    setState(() => hidden.addAll(keys));
    await (await SharedPreferences.getInstance()).setStringList(
      key,
      hidden.toList(),
    );
  }

  void choose(String collection, String code, String title) {
    if (busy) return;
    setState(() {
      source = collection;
      channel = code;
      selectedTitle = title;
      message.clear();
    });
  }

  Future<void> _openNewChatDialog() async {
    final myUid = p.currentStudent?.uid;
    if (myUid == null || myUid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account not linked for messaging.')),
      );
      return;
    }
    List<Map<String, dynamic>> users = [];
    String? loadError;
    bool loading = true;
    bool creating = false;
    bool isGroup = false;
    String query = '';
    final groupTitleCtrl = TextEditingController();
    final selectedUids = <String>{};

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) {
            if (loading && loadError == null && users.isEmpty) {
              FirestoreService()
                  .listChatUsers()
                  .then((list) {
                    if (ctx.mounted) {
                      setDlg(() {
                        users = list;
                        loading = false;
                      });
                    }
                  })
                  .catchError((Object e) {
                    if (ctx.mounted) {
                      setDlg(() {
                        loadError = e is StateError
                            ? e.message
                            : 'Could not load available users.';
                        loading = false;
                      });
                    }
                  });
            }
            final filtered = users.where((u) {
              final text =
                  '${u['full_name']} ${u['student_id']} ${u['department']}'
                      .toLowerCase();
              return text.contains(query.toLowerCase());
            }).toList();

            return AlertDialog(
              title: const Text('New Conversation'),
              content: SizedBox(
                width: 440,
                height: 430,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.person_outline, size: 18),
                          label: Text('Direct Chat'),
                        ),
                        ButtonSegment(
                          value: true,
                          icon: Icon(Icons.groups_outlined, size: 18),
                          label: Text('Study Group'),
                        ),
                      ],
                      selected: {isGroup},
                      onSelectionChanged: creating
                          ? null
                          : (v) => setDlg(() {
                              isGroup = v.first;
                              selectedUids.clear();
                            }),
                    ),
                    const SizedBox(height: 12),
                    if (isGroup) ...[
                      TextField(
                        controller: groupTitleCtrl,
                        maxLength: 120,
                        decoration: const InputDecoration(
                          labelText: 'Group Name *',
                          hintText: 'e.g. CS201 Study Group',
                          border: OutlineInputBorder(),
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search students by name, ID, or dept…',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) => setDlg(() => query = v),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: loading
                          ? const Center(child: CircularProgressIndicator())
                          : loadError != null
                          ? Center(
                              child: Text(
                                loadError!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: muted),
                              ),
                            )
                          : filtered.isEmpty
                          ? const Center(
                              child: Text(
                                'No matching users available',
                                style: TextStyle(color: muted),
                              ),
                            )
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final u = filtered[i];
                                final uid = u['uid'] as String;
                                final name = (u['full_name'] ?? '').toString();
                                final sid = (u['student_id'] ?? '').toString();
                                final dept = (u['department'] ?? '').toString();
                                final sub = [
                                  sid,
                                  if (dept.isNotEmpty) dept,
                                ].join(' · ');

                                if (isGroup) {
                                  return CheckboxListTile(
                                    value: selectedUids.contains(uid),
                                    title: Text(name),
                                    subtitle: Text(sub),
                                    onChanged: creating
                                        ? null
                                        : (v) => setDlg(() {
                                            if (v == true) {
                                              selectedUids.add(uid);
                                            } else {
                                              selectedUids.remove(uid);
                                            }
                                          }),
                                  );
                                }
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: blue.withValues(
                                      alpha: 0.12,
                                    ),
                                    child: Text(
                                      name.isNotEmpty
                                          ? name[0].toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                        color: blue,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  title: Text(name),
                                  subtitle: Text(sub),
                                  trailing: const Icon(
                                    Icons.chat_bubble_outline,
                                    size: 18,
                                    color: blue,
                                  ),
                                  onTap: creating
                                      ? null
                                      : () async {
                                          setDlg(() => creating = true);
                                          try {
                                            final res =
                                                await FirestoreService()
                                                    .startConversation(
                                                      title:
                                                          '${p.currentStudent?.fullName ?? id} & $name',
                                                      members: [uid],
                                                      type: 'direct',
                                                    );
                                            if (ctx.mounted) {
                                              Navigator.pop(ctx);
                                            }
                                            if (mounted) {
                                              choose(
                                                'conversation_messages',
                                                res['docId']!,
                                                res['title']!,
                                              );
                                            }
                                          } catch (e) {
                                            if (ctx.mounted) {
                                              setDlg(() {
                                                creating = false;
                                                loadError = e is StateError
                                                    ? e.message
                                                    : 'Could not start chat.';
                                              });
                                            }
                                          }
                                        },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: creating ? null : () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
                if (isGroup)
                  FilledButton(
                    onPressed: creating || selectedUids.isEmpty
                        ? null
                        : () async {
                            final title = groupTitleCtrl.text.trim();
                            if (title.isEmpty) {
                              setDlg(
                                () => loadError = 'Enter a group name first.',
                              );
                              return;
                            }
                            setDlg(() => creating = true);
                            try {
                              final res = await FirestoreService()
                                  .startConversation(
                                    title: title,
                                    members: selectedUids.toList(),
                                    type: 'group',
                                  );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                choose(
                                  'conversation_messages',
                                  res['docId']!,
                                  res['title']!,
                                );
                              }
                            } catch (e) {
                              if (ctx.mounted) {
                                setDlg(() {
                                  creating = false;
                                  loadError = e is StateError
                                      ? e.message
                                      : 'Could not create group.';
                                });
                              }
                            }
                          },
                    child: const Text('Create Group'),
                  ),
              ],
            );
          },
        ),
      );
    } finally {
      groupTitleCtrl.dispose();
    }
  }

  Widget _chatThread(List<Map<String, dynamic>> list) {
    final ordered = list.reversed.toList();
    if (ordered.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: txt(
            'No messages yet. Write below to start the conversation.',
            14,
            muted,
          ),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: ordered.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final r = ordered[i];
          final isAdminMsg = r['title'] == 'Administration';
          final isMine = !isAdminMsg && r['student_id'] == id;
          final sender = isAdminMsg
              ? 'Administration'
              : (isMine
                    ? 'You'
                    : (r['sender_name'] ?? r['student_id'] ?? 'Student')
                          .toString());
          final ts = r['created'] is Timestamp
              ? DateFormat('MMM d, HH:mm')
                    .format((r['created'] as Timestamp).toDate())
              : '';
          return Align(
            alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isMine
                      ? blue
                      : (isAdminMsg
                            ? const Color(0xffeef2ff)
                            : const Color(0xfff1f5f9)),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          sender,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isMine
                                ? Colors.white.withValues(alpha: 0.9)
                                : (isAdminMsg ? blue : ink),
                          ),
                        ),
                        if (ts.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            ts,
                            style: TextStyle(
                              fontSize: 11,
                              color: isMine
                                  ? Colors.white.withValues(alpha: 0.72)
                                  : muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      (r['message'] ?? '').toString(),
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.38,
                        color: isMine ? Colors.white : ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  int tab = 0;
  int _retryNonce = 0;
  bool busy = false;
  DateTime day = DateTime.now();
  final message = TextEditingController();
  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  StudentPortalState get p => ref.read(studentPortalProvider);
  String get id => p.currentStudent!.studentId;
  FirebaseFirestore get db => FirebaseFirestore.instance;
  Future<void> submitRegistration(String code, String semester) async {
    if (busy) return;
    setState(() => busy = true);
    var result = 'Registration submitted for review.';
    try {
      await FirestoreService().register(code, semester);
    } catch (e) {
      result = e is StateError
          ? e.message
          : 'Check your connection and try again.';
    } finally {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result)));
      }
    }
  }

  Future<void> save(
    String collection,
    Map<String, dynamic> fields, {
    String? key,
  }) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await db.collection(collection).doc(key).set({
        'student_id': id,
        'created': FieldValue.serverTimestamp(),
        ...fields,
      });
      if (mounted) {
        message.clear();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Submitted')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not submit. Check your access or existing requests.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget records(
    String collection,
    Widget Function(List<Map<String, dynamic>>) render, {
    String? group,
    bool shared = false,
  }) {
    Query<Map<String, dynamic>> q = db.collection(collection);
    if (collection == 'conversations') {
      final uid = p.currentStudent?.uid;
      if (uid == null) return txt('Account not linked');
      q = q.where('members', arrayContains: uid);
    } else if (group != null) {
      q = q.where('channel', isEqualTo: group);
    } else if (!shared) {
      q = q.where('student_id', isEqualTo: id);
    }
    q = q.limit(200);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      key: ValueKey('$collection:$group:$_retryNonce'),
      stream: q.snapshots(),
      builder: (_, s) {
        if (s.hasError) {
          return panel(
            Row(
              children: [
                Expanded(
                  child: txt(
                    'Records unavailable. Check your connection and access.',
                    14,
                    muted,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _retryNonce++),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (!s.hasData) return const LinearProgressIndicator();
        final list =
            s.data!.docs.map((d) => {...d.data(), 'docId': d.id}).toList()
              ..sort(
                (a, b) => ((b['created'] as Timestamp?)?.seconds ?? 0)
                    .compareTo((a['created'] as Timestamp?)?.seconds ?? 0),
              );
        return render(list);
      },
    );
  }

  Widget tabs(List<String> names) => Wrap(
    spacing: 8,
    children: [
      for (int i = 0; i < names.length; i++)
        ChoiceChip(
          label: Text(names[i]),
          selected: tab == i,
          onSelected: (_) => setState(() => tab = i),
        ),
    ],
  );
  Widget dropdown(
    String hint,
    Iterable<String> items,
    String value,
    ValueChanged<String> change,
  ) => DropdownButton<String>(
    isExpanded: true,
    dropdownColor: Colors.white,
    style: const TextStyle(color: ink, fontSize: 14),
    value: items.contains(value) ? value : '',
    items: [
      for (final s in {'', ...items})
        DropdownMenuItem(
          value: s,
          child: Text(s.isEmpty ? hint : s, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (v) => setState(() => change(v ?? '')),
  );
  Widget listing(List<Map<String, dynamic>> list, String empty) => panel(
    col([
      if (list.isEmpty) txt(empty, 14, muted),
      for (final r in list)
        ListTile(
          title: txt(
            (r['title'] ??
                    r['course_code'] ??
                    r['department'] ??
                    r['student_id'] ??
                    '')
                .toString(),
            14,
            ink,
            bold,
          ),
          subtitle: txt(
            [
              if (r['title'] != null) r['department'],
              r['type'],
              r['date'],
              r['semester'],
              r['status'],
              r['message'],
              if (r['reviewNote'] is String)
                'Reviewer note: ${r["reviewNote"]}',
              if (r['reviewed'] is Timestamp)
                'Reviewed ${date((r["reviewed"] as Timestamp).toDate())}',
            ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · '),
            14,
            muted,
          ),
        ),
    ]),
  );
  String date(DateTime v) => v.toIso8601String().split('T').first;
  Widget calendar(List<Map<String, dynamic>> list) => col([
    panel(
      CalendarDatePicker(
        key: ValueKey(date(day)),
        initialDate: day,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200),
        onDateChanged: (v) => setState(() => day = v),
      ),
      pad: 0,
    ),
    gap,
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        txt(date(day), 16, ink, bold),
        TextButton(
          onPressed: () => setState(() => day = DateTime.now()),
          child: const Text('Today'),
        ),
      ],
    ),
    gap,
    listing(
      list.where((e) => e['date'] == date(day)).toList(),
      'No entries for this day',
    ),
  ]);
  @override
  Widget build(BuildContext context) {
    final a = ref.watch(studentPortalProvider);
    if (a.currentStudent == null) return txt('Sign in to continue');
    switch (widget.page) {
      case 7:
        return records(
          'academic_events',
          (list) => col([
            Wrap(
              spacing: 8,
              children: [
                for (final x in [
                  'Exam',
                  'Deadline',
                  'Holiday',
                  'Registration',
                  'Result',
                  'Event',
                ])
                  FilterChip(
                    label: Text(x),
                    selected: filter == x,
                    onSelected: (v) => setState(() => filter = v ? x : ''),
                  ),
              ],
            ),
            gap,
            calendar(
              list.where((e) => filter.isEmpty || e['type'] == filter).toList(),
            ),
            gap,
            txt('Upcoming events', 18, ink, bold),
            gap,
            listing(
              upcomingEvents(list, DateTime.now(), filter),
              'No upcoming events',
            ),
          ]),
          shared: true,
        );
      case 8:
        return records('attendance', (list) {
          final summary = AttendanceSummary(
            list,
            DateTime.now(),
            course: course,
          );
          final rows = summary.rows;
          return col([
            grid([
              for (final item in [
                ('Present rate', summary.rate),
                ('Sessions', summary.rows.length.toString()),
                ('Streak', summary.streak.toString()),
                for (final e in summary.counts.entries)
                  (e.key, e.value.toString()),
              ])
                panel(
                  col([txt(item.$1, 13, muted), txt(item.$2, 22, blue, bold)]),
                ),
            ]),
            gap,
            txt(
              'Present rate counts on-time attendance. Late arrivals are listed separately.',
              13,
              muted,
            ),
            if (summary.excluded > 0)
              txt(
                'Excluded future or invalid records: ${summary.excluded}',
                13,
                muted,
              ),
            gap,
            tabs(['Calendar', 'Table']),
            dropdown(
              'All Courses',
              list.map((e) => e['course_code']).whereType<String>(),
              course,
              (s) => course = s,
            ),
            gap,
            if (tab == 0)
              calendar(rows)
            else
              listing(rows, 'No attendance entries'),
          ]);
        });
      case 9:
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: db.doc('academic_settings/semesters').snapshots(),
          builder: (context, settings) {
            if (settings.hasError) {
              return txt('Unable to load semester availability.');
            }
            if (!settings.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final terms = settings.data!.data() ?? {};
            bool closed(String name) =>
                terms[semesterKey(name)]?['open'] == false;
            final graded = a.grades
                .map((g) => g.courseCode.trim().toUpperCase())
                .toSet();
            final courses = a.courses
                .where(
                  (c) =>
                      c.isActive &&
                      !closed(c.semester) &&
                      !graded.contains(c.courseCode.trim().toUpperCase()) &&
                      (filter.isEmpty || c.semester == filter),
                )
                .toList();
            return records(
              'course_registrations',
              (list) => col([
                panel(
                  col([
                    txt('Register for a Course', 18, ink, bold),
                    gap,
                    txt('Filter by Semester'),
                    dropdown(
                      'All semesters',
                      a.courses.map((c) => c.semester),
                      filter,
                      (s) {
                        filter = s;
                        course = '';
                      },
                    ),
                    gap,
                    if (courses.isEmpty)
                      txt(
                        filter.isNotEmpty && closed(filter)
                            ? 'Registration is closed for this semester.'
                            : 'No open, ungraded courses for this selection.',
                      ),
                    txt('Select Course'),
                    dropdown(
                      'Choose course...',
                      courses.map((c) => c.courseCode),
                      course,
                      (s) => course = s,
                    ),
                    gap,
                    FilledButton(
                      onPressed:
                          busy ||
                              !courses.any((c) => c.courseCode == course) ||
                              list.any((e) => e['course_code'] == course)
                          ? null
                          : () {
                              final c = courses.firstWhere(
                                (c) => c.courseCode == course,
                              );
                              submitRegistration(course, c.semester);
                            },
                      child: const Text('Register'),
                    ),
                  ]),
                ),
                space,
                txt('My Registrations (${list.length})', 18, ink, bold),
                gap,
                listing(list, 'No registrations yet'),
              ]),
            );
          },
        );
      case 10:
        return col([
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: busy ? null : request,
              icon: const Icon(Icons.add),
              label: const Text('New Request'),
            ),
          ),
          gap,
          tabs(['Dashboard', 'Requests', 'Requirements']),
          gap,
          if (tab == 2)
            records(
              'clearance_requirements',
              (list) => listing(list, 'No requirements published'),
              shared: true,
            )
          else
            records(
              'clearance_requests',
              (list) => col([
                if (tab == 0) ...[
                  txt('Clearance Dashboard', 18, ink, bold),
                  txt(
                    'Track your clearance status across each department',
                    14,
                    muted,
                  ),
                  gap,
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in clearanceCounts(list).entries)
                        Chip(
                          label: Text(
                            '${e.key[0].toUpperCase()}${e.key.substring(1)} ${e.value}',
                          ),
                        ),
                    ],
                  ),
                  gap,
                ],
                listing(list, 'No requests yet'),
                if (list.isEmpty)
                  TextButton(
                    onPressed: busy ? null : request,
                    child: const Text('Start Clearance'),
                  ),
              ]),
            ),
        ]);
      case 11:
        final matches = search.toLowerCase();
        void sendCurrentMessage() {
          final text = message.text.trim();
          if (busy || text.isEmpty) return;
          save(source, {
            'message': text,
            'sender_name': p.currentStudent?.fullName ?? id,
            if (channel.isNotEmpty) 'channel': channel,
          });
        }

        final menu = panel(
          col([
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search…',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => search = v),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'New Chat or Study Group',
                  onPressed: busy ? null : _openNewChatDialog,
                  icon: const Icon(Icons.add_comment_outlined),
                ),
              ],
            ),
            gap,
            Material(
              color: source == 'direct_messages'
                  ? blue.withValues(alpha: 0.1)
                  : const Color(0xfff8fafc),
              borderRadius: BorderRadius.circular(12),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: source == 'direct_messages' ? blue : line,
                  ),
                ),
                leading: const CircleAvatar(
                  backgroundColor: blue,
                  child: Icon(
                    Icons.support_agent_outlined,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                title: txt('Ask Administration', 14, blue, bold),
                subtitle: txt('Questions, grades, or support', 12, muted),
                onTap: () => choose('direct_messages', '', 'Administration'),
              ),
            ),
            gap,
            txt('Course Channels', 15, ink, bold),
            records(
              'course_registrations',
              (entries) => col([
                for (final code in {
                  ...a.grades.map((g) => g.courseCode),
                  ...entries
                      .where((e) => e['status'] == 'registered')
                      .map((e) => e['course_code'].toString()),
                })
                  if ('$code ${a.getCourseInfo(code)?.courseTitle}'
                      .toLowerCase()
                      .contains(matches))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      selected:
                          source == 'course_messages' && channel == code,
                      leading: const Icon(Icons.tag, size: 20, color: blue),
                      title: txt('#$code General', 14, blue, bold),
                      subtitle: txt(
                        a.getCourseInfo(code)?.courseTitle ?? code,
                        12,
                        muted,
                      ),
                      onTap: () =>
                          choose('course_messages', code, '#$code General'),
                    ),
              ]),
            ),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: txt('Direct Chats & Study Groups', 15, ink, bold),
                ),
                TextButton.icon(
                  onPressed: busy ? null : _openNewChatDialog,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('New'),
                ),
              ],
            ),
            records(
              'conversations',
              (rooms) => col([
                if (rooms.isEmpty)
                  txt(
                    'No chats yet. Tap New to message a classmate or start a study group.',
                    12.5,
                    muted,
                  ),
                for (final room in rooms)
                  if (room['title'].toString().toLowerCase().contains(matches))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      selected:
                          source == 'conversation_messages' &&
                          channel == room['docId'],
                      leading: Icon(
                        (room['members'] as List).length > 2 ||
                                room['type'] == 'group'
                            ? Icons.groups_outlined
                            : Icons.person_outline,
                        color:
                            source == 'conversation_messages' &&
                                channel == room['docId']
                            ? blue
                            : muted,
                      ),
                      title: txt(room['title'].toString(), 14, ink, bold),
                      subtitle: txt(
                        '${(room['members'] as List).length} members',
                        12,
                        muted,
                      ),
                      onTap: () => choose(
                        'conversation_messages',
                        room['docId'],
                        room['title'],
                      ),
                    ),
              ]),
            ),
          ]),
        );
        final thread = panel(
          col([
            if (source.isEmpty) ...[
              space,
              const Icon(Icons.forum_outlined, size: 42, color: blue),
              gap,
              Center(child: txt('Select a conversation', 18, ink, bold)),
              gap,
              Center(
                child: txt(
                  'Ask Administration a question, join a course channel, or start a chat with classmates.',
                  14,
                  muted,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () =>
                        choose('direct_messages', '', 'Administration'),
                    icon: const Icon(Icons.support_agent_outlined),
                    label: const Text('Ask Administration'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openNewChatDialog,
                    icon: const Icon(Icons.add_comment_outlined),
                    label: const Text('Message a Student'),
                  ),
                ],
              ),
              space,
            ] else ...[
              Row(
                children: [
                  if (MediaQuery.sizeOf(context).width < 740)
                    IconButton(
                      tooltip: 'Back to conversations',
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => setState(() {
                        source = '';
                        channel = '';
                        selectedTitle = '';
                      }),
                    ),
                  Expanded(
                    child: col([
                      txt(selectedTitle, 17, ink, bold),
                      txt(
                        source == 'direct_messages'
                            ? 'Direct support thread with Administration'
                            : source == 'course_messages'
                            ? 'Course channel'
                            : 'Conversation',
                        12,
                        muted,
                      ),
                    ]),
                  ),
                ],
              ),
              const Divider(height: 20),
              records(
                source,
                _chatThread,
                group: channel.isEmpty ? null : channel,
              ),
              gap,
              TextField(
                controller: message,
                enabled: !busy,
                maxLength: 2000,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => sendCurrentMessage(),
                decoration: InputDecoration(
                  hintText: source == 'direct_messages'
                      ? 'Ask Administration a question…'
                      : 'Write a message…',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.send),
                    onPressed: busy ? null : sendCurrentMessage,
                  ),
                ),
              ),
            ],
          ]),
        );
        return LayoutBuilder(
          builder: (_, c) => c.maxWidth < 740
              ? (source.isEmpty ? menu : thread)
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 320, child: menu),
                    const SizedBox(width: 16),
                    Expanded(child: thread),
                  ],
                ),
        );
      default:
        final visible = a.grades
            .where((g) => !hidden.contains(alertKey(g)))
            .toList();
        return col([
          tabs([
            'Inbox ${widget.inbox?.unread ?? 0}',
            'Announcements',
            'Grade Alerts ${visible.length}',
          ]),
          gap,
          if (tab == 2)
            panel(
              col([
                if (visible.isEmpty)
                  txt('No grade alerts')
                else
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => dismiss(visible),
                      child: const Text('Clear all'),
                    ),
                  ),
                for (final g in visible.reversed)
                  ListTile(
                    title: txt(
                      a.getCourseInfo(g.courseCode)?.courseTitle ??
                          g.courseCode,
                    ),
                    subtitle: txt(
                      '${g.semester} · Total: ${g.totalScore}/100',
                      13,
                      muted,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        badge(g.letterGrade),
                        IconButton(
                          tooltip: 'Dismiss',
                          onPressed: () => dismiss([g]),
                          icon: const Icon(Icons.close, size: 16),
                        ),
                      ],
                    ),
                  ),
              ]),
            )
          else
            inboxPanel(),
        ]);
    }
  }

  Future<void> markRead(Iterable<InboxItem> items) async {
    try {
      await widget.inbox?.mark(items);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to save read status. Try again.'),
          ),
        );
      }
    }
  }

  Widget inboxPanel() {
    final inbox = widget.inbox;
    if (inbox == null) return txt('Account not linked');
    if (!inbox.ready && !inbox.failed) return const LinearProgressIndicator();
    final items = inbox.items
        .where((item) => tab == 0 || item.announcement)
        .toList();
    return panel(
      col([
        if (inbox.failed)
          txt('Some updates could not be loaded. Check your connection.'),
        if (items.any((i) => !i.read))
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => markRead(items),
              child: const Text('Mark all as read'),
            ),
          ),
        if (items.isEmpty && !inbox.failed)
          txt(tab == 0 ? 'Your inbox is empty' : 'No announcements'),
        for (final item in items) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: item.read ? null : () => markRead([item]),
            title: txt(item.title, 15, ink, item.read ? FontWeight.w500 : bold),
            subtitle: col([
              txt(item.message, 14, ink),
              const SizedBox(height: 6),
              txt(
                [
                  item.direct
                      ? 'Message'
                      : item.announcement
                      ? 'Announcement'
                      : 'Notification',
                  if (item.time != null)
                    DateFormat('MMM d, y · HH:mm').format(item.time!.toLocal()),
                ].join(' · '),
                12,
                muted,
              ),
              if (item.direct)
                TextButton.icon(
                  icon: const Icon(Icons.reply),
                  label: const Text('Reply'),
                  onPressed: () async {
                    await markRead([item]);
                    if (mounted) widget.reply();
                  },
                ),
            ]),
            trailing: item.read
                ? null
                : IconButton(
                    tooltip: 'Mark as read',
                    icon: const Icon(
                      Icons.mark_email_unread_outlined,
                      color: blue,
                    ),
                    onPressed: () => markRead([item]),
                  ),
          ),
          const Divider(),
        ],
      ]),
    );
  }

  Future<void> request() async {
    final form = GlobalKey<FormState>();
    String category = 'Library', title = '', body = '';
    final submit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('New Clearance Request'),
        content: SizedBox(
          width: 400,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final x in [
                      'Library',
                      'Laboratory',
                      'Finance',
                      'Department',
                      'Hostel',
                      'Sports',
                      'Registrar',
                      'Other',
                    ])
                      DropdownMenuItem(value: x, child: Text(x)),
                  ],
                  onChanged: (v) => category = v!,
                ),
                gap,
                TextFormField(
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'e.g. Return borrowed library books',
                  ),
                  onChanged: (v) => title = v.trim(),
                  validator: (_) => title.isEmpty ? 'Enter a title' : null,
                ),
                TextFormField(
                  maxLength: 2000,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'Add any relevant details…',
                  ),
                  onChanged: (v) => body = v.trim(),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
    if (submit == true && mounted) {
      await save('clearance_requests', {
        'department': category,
        'title': title,
        'message': body,
        'status': 'pending',
      });
    }
  }
}
