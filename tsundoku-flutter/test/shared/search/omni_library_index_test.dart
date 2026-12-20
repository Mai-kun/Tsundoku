import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/search/omni_library.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

void main() {
  test(
    'recent items keep group precedence, ties and date fallback semantics',
    () {
      MediaItem card(int id, {bool group = false}) => MediaItem.fromJson({
        'id': '$id',
        'type': 'book',
        'title': 'Title $id',
        'status': 0,
        'isGroup': group,
        'createdAt': '2026-01-02T00:00:00Z',
        if (id % 3 == 0) 'updatedAt': '2026-01-01T22:00:00-03:00',
        if (id % 4 == 0) 'lastActivityAt': 'invalid',
        if (id % 4 == 1) 'lastActivityAt': '2026-01-02T01:00:00.000001Z',
      });
      final cards = List.generate(21, card);
      final groups = [for (var i = 21; i < 29; i++) card(i, group: true)];
      DateTime activity(MediaItem item) =>
          DateTime.tryParse(
            item.lastActivityAt ?? item.updatedAt ?? item.createdAt,
          ) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final original = [...groups, ...cards]
        ..sort((a, b) => activity(b).compareTo(activity(a)));
      final index = OmniLibraryIndex(cards, groups: groups);
      expect(
        index.members.map((item) => item.id),
        orderedEquals(cards.map((item) => item.id)),
      );
      final expected = original.take(5).map((item) => item.id);
      expect(index.recent.map((item) => item.id), expected);
      expect(
        index
            .find('', category: 'all', source: '')
            .map((match) => match.item.id),
        expected,
      );

      final subset = [card(0), card(1), card(2), card(3), card(4), card(5)];
      final filtered = OmniLibraryIndex(subset)
          .find('', category: 'book', source: '');
      subset.sort((a, b) => activity(b).compareTo(activity(a)));
      expect(
        filtered.map((match) => match.item.id),
        subset.take(5).map((item) => item.id),
      );
      expect(OmniLibraryIndex(const []).recent, isEmpty);
    },
  );
}
