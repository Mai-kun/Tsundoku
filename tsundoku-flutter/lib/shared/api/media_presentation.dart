import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../types/dtos.dart';
import '../types/models.dart';
import 'api.dart';
import 'franchises.dart';
import 'server_connections.dart';

final class CoverBlurUnavailable implements Exception {
  const CoverBlurUnavailable();
}

extension CoverBlurApi on TsundokuApi {
  Future<void> setCoverBlur(String id, bool? blurred) async {
    try {
      await requestVoid(
        '$mediaEndpoint/${Uri.encodeComponent(id)}/cover-blur',
        method: 'PATCH',
        contentType: 'application/json',
        body: {'isCoverBlurred': blurred},
      );
    } on ApiError catch (error) {
      // Old servers return an empty 404. Supported servers return a problem
      // response when the requested title no longer exists.
      if (error.status == 404 && error.detail.isEmpty) {
        throw const CoverBlurUnavailable();
      }
      rethrow;
    }
  }

  Future<List<String>> getBlurredCoverSources() => requestJson(
    '/api/settings',
    parse: (json) {
      final sources = (json as Map<String, dynamic>)['blurredCoverSources'];
      if (sources is! List) throw const CoverBlurUnavailable();
      return sources.whereType<String>().toList();
    },
  );
}

/// Refreshes library projections after a server-side cover or rating change.
final mediaPresentationRevisionProvider =
    NotifierProvider<MediaPresentationRevision, int>(
      MediaPresentationRevision.new,
    );

class MediaPresentationRevision extends Notifier<int> {
  @override
  int build() => 0;

  Future<void> setCoverBlur(String id, bool? blurred) =>
      _write((api) => api.setCoverBlur(id, blurred));

  Future<void> setRating(MediaItem item, int? score) => _write((api) async {
    if (item.isGroup) {
      await api.updateFranchise(item.franchiseId ?? item.id, {
        'userRatingOverride': score,
      });
    } else {
      await api.updateMedia(
        item.id,
        UpdateMediaPayload(
          score: score,
          clearScore: score == null,
          clearDetailedScore: score == null,
        ),
      );
    }
  });

  Future<void> setBlurredCoverSources(Set<String> sources) => _write(
    (api) => api.requestVoid(
      '/api/settings',
      method: 'PUT',
      body: {'blurredCoverSources': sources.toList()..sort()},
    ),
  );

  Future<void> _write(Future<void> Function(TsundokuApi api) operation) async {
    final api = ref.read(apiClientProvider);
    final epoch = ref.read(serverSessionEpochProvider);
    await operation(api);
    if (!ref.mounted ||
        !identical(api, ref.read(apiClientProvider)) ||
        epoch != ref.read(serverSessionEpochProvider)) {
      return;
    }
    state++;
  }
}
