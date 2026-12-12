import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api.dart';
import 'server_session.dart';

enum FranchiseCountingMode {
  groupAsOne('GroupAsOne'),
  countMembers('CountMembers');

  const FranchiseCountingMode(this.wireValue);

  final String wireValue;

  static FranchiseCountingMode fromJson(Object? json) {
    final mode = (json as Map<String, dynamic>)['franchiseCountingMode'];
    return mode == countMembers.wireValue ? countMembers : groupAsOne;
  }
}

extension FranchiseCountingApi on TsundokuApi {
  Future<FranchiseCountingMode> getFranchiseCountingMode() =>
      requestJson('/api/settings', parse: FranchiseCountingMode.fromJson);

  Future<FranchiseCountingMode> saveFranchiseCountingMode(
    FranchiseCountingMode mode,
  ) => requestJson(
    '/api/settings',
    method: 'PUT',
    body: {'franchiseCountingMode': mode.wireValue},
    parse: FranchiseCountingMode.fromJson,
  );
}

final franchiseRevisionProvider = NotifierProvider<FranchiseRevision, int>(
  FranchiseRevision.new,
);

class FranchiseRevision extends Notifier<int> {
  @override
  int build() => 0;

  void changed() => state++;
}

typedef FranchiseCountingState = ({
  FranchiseCountingMode mode,
  bool saving,
  int revision,
});

final franchiseCountingProvider =
    AsyncNotifierProvider<FranchiseCountingController, FranchiseCountingState>(
      FranchiseCountingController.new,
    );

class FranchiseCountingController
    extends AsyncNotifier<FranchiseCountingState> {
  @override
  Future<FranchiseCountingState> build() async {
    final api = ref.watch(apiClientProvider);
    final revision = ref.watch(serverDataRevisionProvider);
    return (
      mode: await api.getFranchiseCountingMode(),
      saving: false,
      revision: revision,
    );
  }

  Future<void> save(FranchiseCountingMode mode) async {
    final previous = state.value;
    if (state.isLoading ||
        state.hasError ||
        previous == null ||
        previous.saving ||
        previous.mode == mode) {
      return;
    }

    final api = ref.read(apiClientProvider);
    final revision = ref.read(serverDataRevisionProvider);
    if (revision != previous.revision) return;
    bool isCurrent() =>
        ref.mounted &&
        identical(api, ref.read(apiClientProvider)) &&
        revision == ref.read(serverDataRevisionProvider);
    state = AsyncData((mode: previous.mode, saving: true, revision: revision));
    try {
      final saved = await api.saveFranchiseCountingMode(mode);
      if (!isCurrent()) return;
      state = AsyncData((mode: saved, saving: false, revision: revision));
      ref.read(franchiseRevisionProvider.notifier).changed();
    } catch (_) {
      if (isCurrent()) {
        state = AsyncData(previous);
      }
      rethrow;
    }
  }
}
