import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../../student/data/semesters.dart';

final semesterSettings = FirebaseFirestore.instance.doc(
  'academic_settings/semesters',
);

class SemesterScreen extends StatefulWidget {
  final List<String> courseTerms;
  const SemesterScreen({super.key, required this.courseTerms});
  @override
  State<SemesterScreen> createState() => _SemesterState();
}

class _SemesterState extends State<SemesterScreen> {
  final input = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> save(String label, bool open, {bool create = false}) async {
    final name = semesterName(label);
    final key = semesterKey(name);
    if (busy) return;
    if (name.isEmpty || name.length > 80 || RegExp(r'^__.*__$').hasMatch(key)) {
      setState(
        () => error = 'Enter a valid semester name of up to 80 characters.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await FirebaseFirestore.instance.runTransaction<bool>((
        tx,
      ) async {
        final settings = (await tx.get(semesterSettings)).data() ?? {};
        if (create &&
            semesterCatalog(widget.courseTerms, settings).containsKey(key)) {
          return false;
        }
        tx.set(semesterSettings, {
          key: {'name': name, 'open': open},
        }, SetOptions(merge: true));
        return true;
      });
      if (!mounted) return;
      if (!saved) {
        setState(() => error = 'This semester already exists.');
      } else if (create) {
        input.clear();
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is StateError
              ? e.message
              : 'Could not save. Check your connection and permissions.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Semesters')),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: semesterSettings.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load semester settings.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final settings = snapshot.data!.data() ?? {};
        final names = semesterCatalog(
          widget.courseTerms,
          settings,
        ).values.toList()..sort((a, b) => compareSemesters(b, a));
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Course registration',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Closing a semester pauses new requests and approvals. Existing grades and enrollments stay available.',
            ),
            const SizedBox(height: 20),
            TextField(
              controller: input,
              enabled: !busy,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Semester name',
                hintText: 'Fall 2026',
                border: OutlineInputBorder(),
              ),
            ),
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => save(input.text, false, create: true),
              icon: const Icon(Icons.add),
              label: const Text('Add closed semester'),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 16),
            if (names.isEmpty) const Text('No semesters yet.'),
            for (final name in names)
              Builder(
                builder: (_) {
                  final open = settings[semesterKey(name)]?['open'] != false;
                  final count = widget.courseTerms
                      .where((s) => semesterKey(s) == semesterKey(name))
                      .length;
                  return Card(
                    child: SwitchListTile(
                      title: Text(name),
                      subtitle: Text(
                        '$count courses · ${open ? "Open" : "Closed"}',
                      ),
                      value: open,
                      onChanged: busy ? null : (v) => save(name, v),
                    ),
                  );
                },
              ),
          ],
        );
      },
    ),
  );
}
