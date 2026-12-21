import 'package:dio/dio.dart' show CancelToken;

import '../types/enums.dart';
import '../types/models.dart';
import 'api.dart';

extension FranchisesApi on TsundokuApi {
  Future<void> setFranchiseBookProgress(
    String id,
    int value,
    String bookUnit, {
    String? cycleToken,
  }) => requestVoid(
    '$mediaEndpoint/${Uri.encodeComponent(id)}/progress',
    method: 'PUT',
    body: {
      'currentProgress': value,
      'bookUnit': bookUnit,
      'cycleToken': ?cycleToken,
    },
  );

  Future<FranchiseDetails> getFranchiseDetails(
    String id, {
    CancelToken? cancelToken,
  }) => requestJson(
    '/api/franchises/${Uri.encodeComponent(id)}/details',
    cancelToken: cancelToken,
    parse: (json) => FranchiseDetails.fromJson(json as _Json),
  );

  Future<String> createFranchise(List<String> memberIds, {String? title}) =>
      requestJson(
        '/api/franchises',
        method: 'POST',
        body: {'mediaItemIds': memberIds, 'title': ?title},
        parse: (json) => (json as _Json)['id'] as String,
      );

  Future<void> updateFranchise(String id, Map<String, Object?> changes) =>
      requestVoid(
        '/api/franchises/${Uri.encodeComponent(id)}',
        method: 'PUT',
        body: changes,
      );

  Future<void> deleteFranchise(String id) => requestVoid(
    '/api/franchises/${Uri.encodeComponent(id)}',
    method: 'DELETE',
  );

  Future<void> blacklistFranchiseRecommendation(String id, String itemId) =>
      requestVoid(
        '/api/franchises/${Uri.encodeComponent(id)}/recommendations/'
        '${Uri.encodeComponent(itemId)}/blacklist',
        method: 'POST',
      );
}

typedef _Json = Map<String, dynamic>;

List<T> _readList<T>(_Json json, String key, T Function(_Json) parse) =>
    (json[key] as List? ?? const [])
        .whereType<_Json>()
        .map(parse)
        .toList(growable: false);

List<String> _strings(_Json json, String key) =>
    (json[key] as List? ?? const []).whereType<String>().toList(
      growable: false,
    );

MediaQuote _readQuote(_Json json) {
  final raw = json['quote'];
  final quote = raw is _Json
      ? raw
      : <String, dynamic>{'text': raw is String ? raw : ''};
  String? read(String key) =>
      (quote[key] ?? quote[key[0].toUpperCase() + key.substring(1)]) as String?;
  return MediaQuote(
    id: read('id') ?? '',
    text: read('text') ?? read('quote') ?? '',
    pageOrContext: read('pageOrContext'),
    createdAt: read('createdAt') ?? '',
  );
}

class FranchiseSummary {
  const FranchiseSummary({
    required this.franchiseId,
    required this.title,
    required this.mediaType,
    required this.memberCount,
    this.coverUrl,
    required this.coverUrls,
    this.primaryCoverMediaId,
    this.coverMediaId,
    this.isCoverBlurred = false,
    this.startedAt,
    this.completedAt,
    required this.sortActivityDate,
    required this.completionStatus,
    required this.releaseStatus,
    required this.genres,
    required this.formats,
    required this.authors,
    required this.totalChapters,
    required this.totalPages,
    required this.totalEpisodes,
    required this.sumCurrent,
    required this.sumTotal,
    this.userRating,
  });

  final String franchiseId;
  final String title;
  final String mediaType;
  final int memberCount;
  final String? coverUrl;
  final List<String> coverUrls;
  final String? primaryCoverMediaId;
  final String? coverMediaId;
  final bool isCoverBlurred;
  final String? startedAt;
  final String? completedAt;
  final String sortActivityDate;
  final MediaStatus completionStatus;
  final String releaseStatus;
  final List<String> genres;
  final List<String> formats;
  final List<String> authors;
  final int totalChapters;
  final int totalPages;
  final int totalEpisodes;
  final int sumCurrent;
  final int sumTotal;
  final double? userRating;

  factory FranchiseSummary.fromJson(Map<String, dynamic> json) =>
      FranchiseSummary(
        franchiseId: json['franchiseId'] as String,
        title: json['title'] as String? ?? '',
        mediaType: json['mediaType'] as String? ?? '',
        memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
        coverUrl: json['coverUrl'] as String?,
        coverUrls: _strings(json, 'coverUrls'),
        primaryCoverMediaId: json['primaryCoverMediaId'] as String?,
        coverMediaId: json['coverMediaId'] as String?,
        isCoverBlurred: json['isCoverBlurred'] as bool? ?? false,
        startedAt: json['startedAt'] as String?,
        completedAt: json['completedAt'] as String?,
        sortActivityDate: json['sortActivityDate'] as String? ?? '',
        completionStatus:
            MediaStatus.tryValue(
              (json['completionStatus'] as num?)?.toInt() ?? 0,
            ) ??
            MediaStatus.planned,
        releaseStatus: json['releaseStatus'] as String? ?? '',
        genres: _strings(json, 'genres'),
        formats: _strings(json, 'formats'),
        authors: _strings(json, 'authors'),
        totalChapters: (json['totalChapters'] as num?)?.toInt() ?? 0,
        totalPages: (json['totalPages'] as num?)?.toInt() ?? 0,
        totalEpisodes: (json['totalEpisodes'] as num?)?.toInt() ?? 0,
        sumCurrent: (json['sumCurrent'] as num?)?.toInt() ?? 0,
        sumTotal: (json['sumTotal'] as num?)?.toInt() ?? 0,
        userRating: (json['userRating'] as num?)?.toDouble(),
      );
}

class FranchiseCover {
  const FranchiseCover({
    required this.mediaId,
    required this.title,
    this.coverUrl,
    this.isCoverBlurred = false,
  });

  final String mediaId;
  final String title;
  final String? coverUrl;
  final bool isCoverBlurred;

  factory FranchiseCover.fromJson(Map<String, dynamic> json) => FranchiseCover(
    mediaId: json['mediaId'] as String,
    title: json['title'] as String? ?? '',
    coverUrl: json['coverUrl'] as String?,
    isCoverBlurred: json['isCoverBlurred'] as bool? ?? false,
  );
}

class FranchiseSynopsis {
  const FranchiseSynopsis({
    required this.mediaId,
    required this.title,
    required this.orderIndex,
    this.synopsis,
  });

  final String mediaId;
  final String title;
  final int orderIndex;
  final String? synopsis;

  factory FranchiseSynopsis.fromJson(Map<String, dynamic> json) =>
      FranchiseSynopsis(
        mediaId: json['mediaId'] as String,
        title: json['title'] as String? ?? '',
        orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 0,
        synopsis: json['synopsis'] as String?,
      );
}

class FranchiseMemberProgress {
  const FranchiseMemberProgress({
    required this.mediaId,
    required this.title,
    required this.orderIndex,
    required this.completionStatus,
    required this.currentProgress,
    required this.totalProgress,
    this.userRating,
    this.coverUrl,
    required this.timeSpentMinutes,
    this.progressUnit,
    this.externalRatings = const [],
  });

  final String mediaId;
  final String title;
  final int orderIndex;
  final MediaStatus completionStatus;
  final int currentProgress;
  final int totalProgress;
  final int? userRating;
  final String? coverUrl;
  final double timeSpentMinutes;
  final String? progressUnit;
  final List<FranchiseExternalRating> externalRatings;

  factory FranchiseMemberProgress.fromJson(Map<String, dynamic> json) =>
      FranchiseMemberProgress(
        mediaId: json['mediaId'] as String,
        title: json['title'] as String? ?? '',
        orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 0,
        completionStatus:
            MediaStatus.tryValue(
              (json['completionStatus'] as num?)?.toInt() ?? 0,
            ) ??
            MediaStatus.planned,
        currentProgress: (json['currentProgress'] as num?)?.toInt() ?? 0,
        totalProgress: (json['totalProgress'] as num?)?.toInt() ?? 0,
        userRating: (json['userRating'] as num?)?.toInt(),
        coverUrl: json['coverUrl'] as String?,
        timeSpentMinutes: (json['timeSpentMinutes'] as num?)?.toDouble() ?? 0,
        progressUnit: json['progressUnit'] as String?,
        externalRatings: _readList(
          json,
          'externalRatings',
          FranchiseExternalRating.fromJson,
        ),
      );
}

class FranchiseProgress {
  const FranchiseProgress({
    required this.completedMembers,
    required this.totalMembers,
    required this.sumCurrent,
    required this.sumTotal,
    required this.totalTimeMinutes,
  });

  final int completedMembers;
  final int totalMembers;
  final int sumCurrent;
  final int sumTotal;
  final double totalTimeMinutes;

  factory FranchiseProgress.fromJson(Map<String, dynamic> json) =>
      FranchiseProgress(
        completedMembers: (json['completedMembers'] as num?)?.toInt() ?? 0,
        totalMembers: (json['totalMembers'] as num?)?.toInt() ?? 0,
        sumCurrent: (json['sumCurrent'] as num?)?.toInt() ?? 0,
        sumTotal: (json['sumTotal'] as num?)?.toInt() ?? 0,
        totalTimeMinutes: (json['totalTimeMinutes'] as num?)?.toDouble() ?? 0,
      );
}

class FranchiseQuote {
  const FranchiseQuote({
    required this.mediaId,
    required this.memberTitle,
    required this.quote,
  });

  final String mediaId;
  final String memberTitle;
  final MediaQuote quote;

  factory FranchiseQuote.fromJson(Map<String, dynamic> json) => FranchiseQuote(
    mediaId: json['mediaId'] as String,
    memberTitle: json['memberTitle'] as String? ?? '',
    quote: _readQuote(json),
  );
}

class FranchiseNote {
  const FranchiseNote({
    required this.mediaId,
    required this.memberTitle,
    required this.notes,
  });

  final String mediaId;
  final String memberTitle;
  final String notes;

  factory FranchiseNote.fromJson(Map<String, dynamic> json) => FranchiseNote(
    mediaId: json['mediaId'] as String,
    memberTitle: json['memberTitle'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
  );
}

class FranchiseFile {
  const FranchiseFile({
    required this.mediaId,
    required this.memberTitle,
    required this.file,
  });

  final String mediaId;
  final String memberTitle;
  final MediaAttachment file;

  factory FranchiseFile.fromJson(Map<String, dynamic> json) => FranchiseFile(
    mediaId: json['mediaId'] as String,
    memberTitle: json['memberTitle'] as String? ?? '',
    file: MediaAttachment.fromJson(json['file'] as _Json),
  );
}

class FranchiseGallery {
  const FranchiseGallery({
    required this.mediaId,
    required this.memberTitle,
    required this.image,
  });

  final String mediaId;
  final String memberTitle;
  final MediaGalleryItem image;

  factory FranchiseGallery.fromJson(Map<String, dynamic> json) =>
      FranchiseGallery(
        mediaId: json['mediaId'] as String,
        memberTitle: json['memberTitle'] as String? ?? '',
        image: MediaGalleryItem.fromJson(json['image'] as _Json),
      );
}

class FranchiseExternalRating {
  const FranchiseExternalRating({
    required this.source,
    required this.rating,
    required this.ratedMembers,
  });

  final String source;
  final double rating;
  final int ratedMembers;

  factory FranchiseExternalRating.fromJson(Map<String, dynamic> json) =>
      FranchiseExternalRating(
        source: json['source'] as String? ?? '',
        rating: (json['rating'] as num?)?.toDouble() ?? 0,
        ratedMembers: (json['ratedMembers'] as num?)?.toInt() ?? 0,
      );
}

class FranchiseRecommendation {
  const FranchiseRecommendation({
    required this.mediaId,
    required this.title,
    this.coverUrl,
    this.isCoverBlurred = false,
    required this.matchConfidence,
    required this.evidenceSummary,
  });

  final String mediaId;
  final String title;
  final String? coverUrl;
  final bool isCoverBlurred;
  final int matchConfidence;
  final String evidenceSummary;

  factory FranchiseRecommendation.fromJson(Map<String, dynamic> json) =>
      FranchiseRecommendation(
        mediaId: json['mediaId'] as String,
        title: json['title'] as String? ?? '',
        coverUrl: json['coverUrl'] as String?,
        isCoverBlurred: json['isCoverBlurred'] as bool? ?? false,
        matchConfidence: (json['matchConfidence'] as num?)?.toInt() ?? 0,
        evidenceSummary: json['evidenceSummary'] as String? ?? '',
      );
}

class FranchiseDetails {
  const FranchiseDetails({
    required this.summary,
    this.customTitle,
    this.customCoverUrl,
    this.userRatingOverride,
    this.updatedAt,
    required this.pooledCovers,
    required this.synopses,
    required this.memberProgress,
    required this.progress,
    required this.quotes,
    required this.notes,
    required this.files,
    required this.staff,
    required this.cast,
    required this.gallery,
    required this.externalRatings,
    required this.members,
    required this.recommendations,
  });

  final FranchiseSummary summary;
  final String? customTitle;
  final String? customCoverUrl;
  final double? userRatingOverride;
  final String? updatedAt;
  final List<FranchiseCover> pooledCovers;
  final List<FranchiseSynopsis> synopses;
  final List<FranchiseMemberProgress> memberProgress;
  final FranchiseProgress progress;
  final List<FranchiseQuote> quotes;
  final List<FranchiseNote> notes;
  final List<FranchiseFile> files;
  final List<StaffMember> staff;
  final List<CastMember> cast;
  final List<FranchiseGallery> gallery;
  final List<FranchiseExternalRating> externalRatings;
  final List<MediaItem> members;
  final List<FranchiseRecommendation> recommendations;

  factory FranchiseDetails.fromJson(Map<String, dynamic> json) =>
      FranchiseDetails(
        summary: FranchiseSummary.fromJson(json['summary'] as _Json),
        customTitle: json['customTitle'] as String?,
        customCoverUrl: json['customCoverUrl'] as String?,
        userRatingOverride: (json['userRatingOverride'] as num?)?.toDouble(),
        updatedAt: json['updatedAt'] as String?,
        pooledCovers: _readList(json, 'pooledCovers', FranchiseCover.fromJson),
        synopses: _readList(json, 'synopses', FranchiseSynopsis.fromJson),
        memberProgress: _readList(
          json,
          'memberProgress',
          FranchiseMemberProgress.fromJson,
        ),
        progress: FranchiseProgress.fromJson(json['progress'] as _Json),
        quotes: _readList(json, 'quotes', FranchiseQuote.fromJson),
        notes: _readList(json, 'notes', FranchiseNote.fromJson),
        files: _readList(json, 'files', FranchiseFile.fromJson),
        staff: _readList(json, 'staff', StaffMember.fromJson),
        cast: _readList(json, 'cast', CastMember.fromJson),
        gallery: _readList(json, 'gallery', FranchiseGallery.fromJson),
        externalRatings: _readList(
          json,
          'externalRatings',
          FranchiseExternalRating.fromJson,
        ),
        members: _readList(json, 'members', MediaItem.fromJson),
        recommendations: _readList(
          json,
          'recommendations',
          FranchiseRecommendation.fromJson,
        ),
      );
}
