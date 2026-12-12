import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/types/dtos.dart';
import '../../shared/types/models.dart';
import '../../shared/utils/swr_cache.dart';
import '../prefetch-details/media_detail_prefetch.dart';

final calendarScheduleCacheProvider =
    serverSwrCacheProvider<CalendarScheduleDto>();

final saveAutoRefreshIntervalProvider =
    Provider<Future<MediaDetail> Function(String, int?)>((ref) {
      final api = ref.watch(apiClientProvider);
      final revision = ref.watch(serverDataRevisionProvider);
      return (id, days) async {
        final updated = await api.setAutoRefreshInterval(id, days);
        if (ref.mounted && revision == ref.read(serverDataRevisionProvider)) {
          ref.read(mediaDetailCacheProvider).set(id, updated);
          ref.invalidate(calendarScheduleCacheProvider);
        }
        return updated;
      };
    });
