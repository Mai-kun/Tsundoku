/// 1:1 port of `mediatracker-ui/src/features/prefetch-details/externalDetailPrefetch.ts`.
///
/// Cache search-result details in memory for 10 minutes, matching the server cache lifetime.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/types/models.dart';
import '../../shared/utils/prefetch_cache.dart';

const Duration detailsTtl = Duration(minutes: 10);

final externalDetailsCacheProvider = Provider<PrefetchCache<ExternalMedia>>((
  ref,
) {
  ref.watch(serverDataRevisionProvider);
  return createPrefetchCache<ExternalMedia>(detailsTtl.inMilliseconds);
});

/// Include the provider in the cache key so separate source records never share a response.
String detailsKey(String type, ExternalMedia item) =>
    '$type:${item.externalSource ?? ''}:${item.externalId.isNotEmpty ? item.externalId : item.title}';

///
/// Treat a null response as a failed load to avoid caching a temporary outage for 10 minutes.
/// Callers can still display metadata from the original search result.
Future<ExternalMedia> loadExternalDetailsCore(
  PrefetchCache<ExternalMedia> cache,
  TsundokuApi api,
  String type,
  ExternalMedia item,
) {
  return cache.load(detailsKey(type, item), () async {
    final result = await api.getExternalDetails(
      type,
      item.externalId,
      item.title,
      source: item.externalSource,
    );
    if (result == null) {
      throw StateError('External details unavailable');
    }
    return result;
  });
}

Future<ExternalMedia> loadExternalDetails(
  Ref ref,
  String type,
  ExternalMedia item,
) {
  return loadExternalDetailsCore(
    ref.read(externalDetailsCacheProvider),
    ref.read(apiClientProvider),
    type,
    item,
  );
}
