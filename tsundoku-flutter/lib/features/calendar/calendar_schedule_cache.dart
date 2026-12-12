import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/api/api.dart';
import '../../shared/types/dtos.dart';
import '../../shared/types/models.dart';
import '../../shared/utils/swr_cache.dart';
import '../prefetch-details/media_detail_prefetch.dart';

final calendarScheduleCacheProvider = Provider<SwrCache<CalendarScheduleDto>>(
  (_) => SwrCache(),
);

final saveAutoRefreshIntervalProvider =
    Provider<Future<MediaDetail> Function(String, int?)>((ref) {
      final api = ref.watch(apiClientProvider);
      return (id, days) async {
        final updated = await api.setAutoRefreshInterval(id, days);
        if (ref.mounted) {
          ref.read(mediaDetailCacheProvider).set(id, updated);
          ref.invalidate(calendarScheduleCacheProvider);
        }
        return updated;
      };
    });
