import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/providers/auth_provider.dart';

class InboxItem {
  final String source, id, title, message;
  final DateTime? time;
  final bool read;
  String get key => '${source}_$id';
  bool get direct => source == 'direct_messages';
  bool get announcement => source == 'announcements';
  InboxItem(
    this.source,
    this.id,
    Map<String, dynamic> data,
    Set<String> receipts,
  ) : title = (data['title'] ?? 'Update').toString(),
      message = (data['message'] ?? '').toString(),
      time = stamp(data['created'] ?? data['timestamp']),
      read = source == 'notifications'
          ? data['isRead'] == true
          : receipts.contains('${source}_$id');
  static DateTime? stamp(dynamic value) =>
      value is Timestamp ? value.toDate() : DateTime.tryParse(value.toString());
}

List<InboxItem> inboxRows(
  Map<String, Map<String, Map<String, dynamic>>> feeds,
  Set<String> receipts,
) {
  final items = [
    for (final feed in feeds.entries)
      for (final doc in feed.value.entries)
        if (feed.key != 'direct_messages' ||
            doc.value['title'] == 'Administration')
          InboxItem(feed.key, doc.key, doc.value, receipts),
  ];
  items.sort(
    (a, b) => (b.time?.microsecondsSinceEpoch ?? 0).compareTo(
      a.time?.microsecondsSinceEpoch ?? 0,
    ),
  );
  return items;
}

class StudentInbox extends ChangeNotifier {
  final _db = FirebaseFirestore.instance;
  final String student;
  final _subs = <StreamSubscription>[];
  final _feeds = <String, Map<String, Map<String, dynamic>>>{};
  final _errors = <String>{};
  Set<String>? _receipts;
  List<InboxItem> items = [];
  bool get failed => _errors.isNotEmpty;
  bool get ready => _receipts != null && _feeds.length == 3;
  int get unread => items.where((i) => !i.read).length;
  CollectionReference<Map<String, dynamic>> get receipts =>
      _db.collection('students').doc(student).collection('read_receipts');

  StudentInbox(this.student) {
    watch('receipts', receipts);
    watch('announcements', _db.collection('announcements'));
    watch(
      'notifications',
      _db.collection('notifications').where('userId', isEqualTo: student),
    );
    watch(
      'direct_messages',
      _db.collection('direct_messages').where('student_id', isEqualTo: student),
    );
  }
  void watch(String name, Query<Map<String, dynamic>> query) {
    _subs.add(
      query.snapshots().listen(
        (snapshot) {
          _errors.remove(name);
          if (name == 'receipts') {
            _receipts = snapshot.docs.map((d) => d.id).toSet();
          } else {
            _feeds[name] = {for (final d in snapshot.docs) d.id: d.data()};
          }
          if (_receipts != null) items = inboxRows(_feeds, _receipts!);
          notifyListeners();
        },
        onError: (Object error) {
          _errors.add(name);
          notifyListeners();
        },
      ),
    );
  }

  Future<void> mark(Iterable<InboxItem> selected) async {
    final pending = selected.where((i) => !i.read).toList();
    for (int start = 0; start < pending.length; start += 400) {
      final batch = _db.batch();
      for (final item in pending.skip(start).take(400)) {
        if (item.source == 'notifications') {
          batch.update(_db.collection('notifications').doc(item.id), {
            'isRead': true,
          });
        } else {
          batch.set(receipts.doc(item.key), {
            'readAt': FieldValue.serverTimestamp(),
          });
        }
      }
      await batch.commit();
    }
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }
}

final studentInboxProvider = ChangeNotifierProvider.autoDispose<StudentInbox?>((
  ref,
) {
  final session = ref.watch(authSessionProvider).valueOrNull;
  final student = session?.student;
  final id = (student?.uid?.isNotEmpty == true) ? student!.studentId : null;
  if (id == null) return null;
  return StudentInbox(id);
});
