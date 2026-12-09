import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api.dart';

class FranchiseRelationBackfill {
  const FranchiseRelationBackfill({
    required this.jobId,
    required this.uncheckedCount,
  });

  final String? jobId;
  final int uncheckedCount;
}

extension FranchiseRelationsApi on TsundokuApi {
  static const _relationsPath = '/api/settings/franchises/relations';

  Future<int> getUncheckedFranchiseRelations() => requestJson(
    _relationsPath,
    trackActivity: false,
    parse: (json) =>
        ((json as Map<String, dynamic>)['uncheckedCount'] as num).toInt(),
  );

  Future<FranchiseRelationBackfill> startFranchiseRelationBackfill() =>
      requestJson(
        _relationsPath,
        method: 'POST',
        parse: (json) {
          final data = json as Map<String, dynamic>;
          return FranchiseRelationBackfill(
            jobId: data['jobId'] as String?,
            uncheckedCount: (data['uncheckedCount'] as num).toInt(),
          );
        },
      );
}

final uncheckedFranchiseRelationsProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(apiClientProvider).getUncheckedFranchiseRelations(),
);
