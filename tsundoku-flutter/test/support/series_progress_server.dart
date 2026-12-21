import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

/// In-memory fixture for the existing series progress and status endpoints.
class SeriesProgressServer implements HttpClientAdapter {
  SeriesProgressServer({
    this.status = MediaStatus.planned,
    this.dropReason,
    this.dropNotes,
    this.seasonLengths = const [1, 2],
  });

  MediaStatus status;
  String? dropReason;
  String? dropNotes;
  final List<int> seasonLengths;
  bool rejectReads = false;
  final episodes = [0, 0];
  final seasonStatuses = [MediaStatus.planned, MediaStatus.planned];
  final writes = <(String, int)>[];
  final gates = <(String, int), Completer<bool>>{};
  late final TsundokuApi api = _SeriesProgressApi(this);

  int get total => episodes[0] + episodes[1];

  MediaDetail get detail => MediaDetail.fromJson(_payload());

  Map<String, Object?> _payload() => {
    'id': 'm1',
    'type': 'tvshow',
    'title': 'Series progress fixture',
    'status': status.value,
    'createdAt': '2024-01-01T00:00:00Z',
    'totalEpisodesWatched': total,
    'totalEpisodesCount': seasonLengths[0] + seasonLengths[1],
    'dropReason': dropReason,
    'dropNotes': dropNotes,
    'seasons': [
      for (var index = 0; index < episodes.length; index++)
        {
          'id': 's${index + 1}',
          'tvShowId': 'm1',
          'title': 'Season ${index + 1}',
          'seasonNumber': index + 1,
          'currentEpisode': episodes[index],
          'totalEpisodes': seasonLengths[index],
          'status': seasonStatuses[index].value,
        },
    ],
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '[]',
    options.method == 'GET' ? 200 : 404,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  Future<void> _writeProgress(
    (String, int) write, {
    String? dropReason,
    String? dropNotes,
  }) async {
    writes.add(write);
    final (target, value) = write;
    final gate = gates.remove(write);
    if (gate != null && !await gate.future) {
      throw StateError('Fixture rejected request');
    }
    if (target == 'status') {
      final next = MediaStatus.fromValue(value);
      if (status == MediaStatus.completed && next != status) {
        episodes.fillRange(0, episodes.length, 0);
      }
      status = next;
      this.dropReason = dropReason;
      this.dropNotes = dropNotes;
    } else {
      final index = target == 's1' ? 0 : 1;
      final previous = episodes[index];
      final previousTotal = total;
      episodes[index] = value.clamp(0, seasonLengths[index]);
      if (previous == 0 && episodes[index] == 1) {
        seasonStatuses[index] = MediaStatus.inProgress;
      }
      if (previousTotal == 0 && total == 1) status = MediaStatus.inProgress;
    }
  }

  @override
  void close({bool force = false}) {}
}

class _SeriesProgressApi extends TsundokuApi {
  _SeriesProgressApi(this.server)
    : super(
        Dio(BaseOptions(baseUrl: 'http://localhost:5150'))
          ..httpClientAdapter = server,
      );

  final SeriesProgressServer server;

  @override
  Future<MediaDetail> getMediaItem(String id) async {
    if (server.rejectReads) throw StateError('Fixture rejected reload');
    return server.detail;
  }

  @override
  Future<void> setSeasonProgress(
    String id,
    int currentEpisode, {
    String? cycleToken,
  }) => server._writeProgress((id, currentEpisode));

  @override
  Future<void> updateStatus(
    String id,
    MediaStatus status, {
    String? cycleToken,
  }) => server._writeProgress(('status', status.value));

  @override
  Future<void> updateStatusWithDropInfo(
    String id,
    MediaStatus status, {
    String? cycleToken,
    String? dropReason,
    String? dropNotes,
  }) => server._writeProgress(
    ('status', status.value),
    dropReason: dropReason,
    dropNotes: dropNotes,
  );
}
