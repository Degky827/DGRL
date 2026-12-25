import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class AuditLogsScreen extends StatelessWidget {
  const AuditLogsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audit Logs')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('audit_logs')
            .orderBy('created', descending: true)
            .limit(100)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Unable to load audit logs. Check access.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No audit logs recorded yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final d = docs[i].data();
              final action = (d['action'] ?? 'event').toString();
              final target = (d['target'] ?? '').toString();
              final course = (d['course_code'] ?? '').toString();
              final semester = (d['semester'] ?? '').toString();
              final actor = (d['actor'] ?? '').toString();
              final ts = d['created'] is Timestamp
                  ? DateFormat('MMM d, y · HH:mm')
                        .format((d['created'] as Timestamp).toDate())
                  : 'Pending timestamp';
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF1565C0).withValues(alpha: 0.12),
                    child: const Icon(
                      Icons.history_edu_outlined,
                      color: Color(0xFF1565C0),
                    ),
                  ),
                  title: Text(
                    [action, if (target.isNotEmpty) target, if (course.isNotEmpty) course]
                        .join(' · '),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [
                      if (semester.isNotEmpty) semester,
                      if (actor.isNotEmpty) 'Actor: $actor',
                      ts,
                    ].join(' · '),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
