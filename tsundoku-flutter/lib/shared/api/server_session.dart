import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef ServerConnection = ({String? profileId, String url, String? token});

typedef ServerSession = ({
  ServerConnection? connection,
  int epoch,
  int dataRevision,
});

final serverSessionProvider =
    NotifierProvider<ServerSessionController, ServerSession>(
      ServerSessionController.new,
    );

final serverSessionEpochProvider = Provider<int>(
  (ref) => ref.watch(serverSessionProvider.select((session) => session.epoch)),
);

final serverSessionNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>((
  ref,
) {
  ref.watch(serverSessionEpochProvider);
  return GlobalKey<NavigatorState>();
});

/// Also advances for explicit library resets and reloads on the same connection.
final serverDataRevisionProvider = Provider<int>(
  (ref) => ref.watch(
    serverSessionProvider.select((session) => session.dataRevision),
  ),
);

class ServerSessionController extends Notifier<ServerSession> {
  @override
  ServerSession build() => (connection: null, epoch: 0, dataRevision: 0);

  void activate(ServerConnection connection) {
    state = (
      connection: connection,
      epoch: state.epoch + 1,
      dataRevision: state.dataRevision + 1,
    );
  }

  void invalidateData() {
    state = (
      connection: state.connection,
      epoch: state.epoch,
      dataRevision: state.dataRevision + 1,
    );
  }
}

/// The application remounts server views on a data reset. This guard covers
/// completions between the reset and the frame that disposes the old views.
mixin ServerDataState<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  late final int _serverDataRevision;

  @override
  void initState() {
    super.initState();
    _serverDataRevision = ref.read(serverDataRevisionProvider);
  }

  bool get isCurrentServerData =>
      mounted && _serverDataRevision == ref.read(serverDataRevisionProvider);
}
