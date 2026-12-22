import 'package:flutter_test/flutter_test.dart';
import 'package:grade/features/student/data/student_inbox.dart';

void main() {
  test('inbox sorts newest first and excludes student outgoing messages', () {
    final rows = inboxRows(
      {
        'announcements': {
          'a': {'created': '2026-01-01', 'title': 'Welcome'},
        },
        'direct_messages': {
          'd': {'created': '2026-01-03', 'title': 'Administration'},
          'sent': {'message': 'Question'},
        },
        'notifications': {
          'n': {'timestamp': '2026-01-02', 'isRead': true},
        },
      },
      {'announcements_a'},
    );
    expect(rows.map((r) => r.id), ['d', 'n', 'a']);
    expect(rows.where((r) => !r.read).single.direct, isTrue);
  });
  test('read receipts are scoped to the source', () {
    final rows = inboxRows(
      {
        'announcements': {'a': {}},
        'direct_messages': {
          'a': {'title': 'Administration'},
        },
      },
      {'direct_messages_a'},
    );
    expect(rows.singleWhere((r) => r.announcement).read, isFalse);
    expect(rows.singleWhere((r) => r.direct).read, isTrue);
  });
}
