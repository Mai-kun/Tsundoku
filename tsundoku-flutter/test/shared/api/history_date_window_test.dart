import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';

import 'api_test.dart' show StubAdapter, jsonBody;

void main() {
  test(
    'both history pickers send local midnight boundaries and legacy date',
    () async {
      final adapter = StubAdapter((_) => jsonBody([]));
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
        ..httpClientAdapter = adapter;
      addTearDown(dio.close);
      final api = TsundokuApi(dio);
      await api.getHistoryEvents(date: '2026-03-29');
      await api.getHistoryEvents(mediaId: 'item', date: '2026-10-25');
      await api.getHistoryEvents(mediaId: 'item');

      expect(adapter.seen.first.queryParameters, {
        'date': '2026-03-29',
        'fromUtc': DateTime(2026, 3, 29).toUtc().toIso8601String(),
        'toUtc': DateTime(2026, 3, 30).toUtc().toIso8601String(),
      });
      expect(adapter.seen[1].queryParameters, {
        'mediaId': 'item',
        'date': '2026-10-25',
        'fromUtc': DateTime(2026, 10, 25).toUtc().toIso8601String(),
        'toUtc': DateTime(2026, 10, 26).toUtc().toIso8601String(),
      });
      expect(adapter.seen.last.queryParameters, {'mediaId': 'item'});
    },
  );
}
