/// Request payloads serialize with toJson. Read-only response models only
/// need fromJson.
library;

import 'package:collection/collection.dart';

import 'enums.dart';
import 'import_file_report.dart';
import 'models.dart' show ExternalMedia, MediaItem;

// ---------------------------------------------------------------------------
// Pending matches / duplicate conflicts (read-only).
// ---------------------------------------------------------------------------

/// Marker of a duplicate conflict (`PendingMatchesJson` object shape on the
/// server): the row was parked in review because the title being added matches
/// one already in the library, and the verdict — merge the sources or keep
/// both — is the user's to make.
class DuplicateConflictDto {
  final String conflictType;
  final String existingMediaId;
  final String existingTitle;
  final String? incomingSource;
  final String? incomingExternalId;
  final String? incomingTitle;
  final int? matchPercentage;
  final String? matchReason;
  final String? existingOriginalTitle;
  final String? existingCoverUrl;
  final String? existingAuthor;
  final int? existingReleaseYear;
  final int? existingTotalCount;
  final int? existingScore;
  final String? incomingOriginalTitle;
  final String? incomingCoverUrl;
  final String? incomingAuthor;
  final int? incomingReleaseYear;
  final int? incomingTotalCount;

  const DuplicateConflictDto({
    required this.conflictType,
    required this.existingMediaId,
    required this.existingTitle,
    required this.incomingSource,
    required this.incomingExternalId,
    required this.incomingTitle,
    this.matchPercentage,
    this.matchReason,
    this.existingOriginalTitle,
    this.existingCoverUrl,
    this.existingAuthor,
    this.existingReleaseYear,
    this.existingTotalCount,
    this.existingScore,
    this.incomingOriginalTitle,
    this.incomingCoverUrl,
    this.incomingAuthor,
    this.incomingReleaseYear,
    this.incomingTotalCount,
  });

  factory DuplicateConflictDto.fromJson(Map<String, dynamic> json) =>
      DuplicateConflictDto(
        conflictType: json['conflictType'] as String,
        existingMediaId: json['existingMediaId'] as String,
        existingTitle: json['existingTitle'] as String,
        incomingSource: json['incomingSource'] as String?,
        incomingExternalId: json['incomingExternalId'] as String?,
        incomingTitle: json['incomingTitle'] as String?,
        matchPercentage: _int(json['matchPercentage']),
        matchReason: json['matchReason'] as String?,
        existingOriginalTitle: json['existingOriginalTitle'] as String?,
        existingCoverUrl: json['existingCoverUrl'] as String?,
        existingAuthor: json['existingAuthor'] as String?,
        existingReleaseYear: _int(json['existingReleaseYear']),
        existingTotalCount: _int(json['existingTotalCount']),
        existingScore: _int(json['existingScore']),
        incomingOriginalTitle: json['incomingOriginalTitle'] as String?,
        incomingCoverUrl: json['incomingCoverUrl'] as String?,
        incomingAuthor: json['incomingAuthor'] as String?,
        incomingReleaseYear: _int(json['incomingReleaseYear']),
        incomingTotalCount: _int(json['incomingTotalCount']),
      );

  @override
  bool operator ==(Object other) =>
      other is DuplicateConflictDto &&
      other.conflictType == conflictType &&
      other.existingMediaId == existingMediaId &&
      other.existingTitle == existingTitle &&
      other.incomingSource == incomingSource &&
      other.incomingExternalId == incomingExternalId &&
      other.incomingTitle == incomingTitle &&
      other.matchPercentage == matchPercentage;

  @override
  int get hashCode => Object.hash(
    conflictType,
    existingMediaId,
    existingTitle,
    incomingSource,
    incomingExternalId,
    incomingTitle,
    matchPercentage,
  );
}

/// One row of the "review ambiguous matches" screen
/// (`GET /api/media/pending-matches`). Mirrors `PendingMatchReviewDto` on the
/// server.
class PendingMatchItemDto {
  final String id;
  final String title;
  final String? romajiTitle;
  final String? originalTitle;
  final List<String>? altTitles;
  final String type;
  final bool? isAnime;
  final int? releaseYear;
  final String? author;
  final int? currentProgress;
  final int? totalCount;
  final String? countryOfOrigin;
  final String? mangaFormat;
  final List<ExternalMedia> candidates;

  /// Set when the row is a duplicate-conflict verdict instead of a candidate list.
  final DuplicateConflictDto? duplicate;

  const PendingMatchItemDto({
    required this.id,
    required this.title,
    required this.romajiTitle,
    required this.originalTitle,
    required this.altTitles,
    required this.type,
    required this.isAnime,
    required this.releaseYear,
    required this.author,
    required this.currentProgress,
    required this.totalCount,
    required this.countryOfOrigin,
    required this.mangaFormat,
    required this.candidates,
    required this.duplicate,
  });

  factory PendingMatchItemDto.fromJson(Map<String, dynamic> json) =>
      PendingMatchItemDto(
        id: json['id'] as String,
        title: json['title'] as String,
        romajiTitle: json['romajiTitle'] as String?,
        originalTitle: json['originalTitle'] as String?,
        altTitles: (json['altTitles'] as List<Object?>?)
            ?.cast<String>()
            .toList(),
        type: json['type'] as String,
        isAnime: json['isAnime'] as bool?,
        releaseYear: _int(json['releaseYear']),
        author: json['author'] as String?,
        currentProgress: _int(json['currentProgress']),
        totalCount: _int(json['totalCount']),
        countryOfOrigin: json['countryOfOrigin'] as String?,
        mangaFormat: json['mangaFormat'] as String?,
        candidates: (json['candidates'] as List<Object?>? ?? const [])
            .map((e) => ExternalMedia.fromJson(e as Map<String, dynamic>))
            .toList(),
        duplicate: json['duplicate'] == null
            ? null
            : DuplicateConflictDto.fromJson(
                json['duplicate'] as Map<String, dynamic>,
              ),
      );

  @override
  bool operator ==(Object other) =>
      other is PendingMatchItemDto &&
      other.id == id &&
      other.title == title &&
      other.candidates == candidates &&
      other.duplicate == duplicate;

  @override
  int get hashCode => Object.hash(id, title, candidates, duplicate);
}

int? _int(Object? v) => v == null ? null : (v as num).toInt();

/// Normalizes dates to full ISO8601 YYYY-MM-DD for backend DateTime? deserialization.
String? normalizeIsoDate(String? raw, [int? fallbackYear]) {
  if (raw == null) {
    return (fallbackYear != null && fallbackYear > 0)
        ? '$fallbackYear-01-01'
        : null;
  }
  final s = raw.trim();
  if (s.isEmpty) {
    return (fallbackYear != null && fallbackYear > 0)
        ? '$fallbackYear-01-01'
        : null;
  }
  final fullMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (fullMatch != null) {
    return '${fullMatch.group(1)}-${fullMatch.group(2)}-${fullMatch.group(3)}';
  }
  final ymMatch = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(s);
  if (ymMatch != null) {
    return '${ymMatch.group(1)}-${ymMatch.group(2)}-01';
  }
  final yMatch = RegExp(r'^(\d{4})$').firstMatch(s);
  if (yMatch != null) {
    return '${yMatch.group(1)}-01-01';
  }
  final slashMatch = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})$').firstMatch(s);
  if (slashMatch != null) {
    final y = slashMatch.group(1)!;
    final m = slashMatch.group(2)!.padLeft(2, '0');
    final d = slashMatch.group(3)!.padLeft(2, '0');
    return '$y-$m-$d';
  }
  final parsed = DateTime.tryParse(s);
  if (parsed != null) {
    final y = parsed.year.toString().padLeft(4, '0');
    final m = parsed.month.toString().padLeft(2, '0');
    final d = parsed.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
  final anyYear = RegExp(r'\b(18\d\d|19\d\d|20\d\d|21\d\d)\b').firstMatch(s);
  if (anyYear != null) {
    return '${anyYear.group(1)}-01-01';
  }
  if (fallbackYear != null && fallbackYear > 0) {
    return '$fallbackYear-01-01';
  }
  return null;
}

// ---------------------------------------------------------------------------
// Custom lists.
// ---------------------------------------------------------------------------

class CustomListSummary {
  final String id;
  final String name;
  final String? description;
  final String? icon;
  final String? color;
  final int itemsCount;
  final String updatedAt;
  final List<String?> previewCovers;
  final bool isSmart;
  final String? smartQueryJson;

  const CustomListSummary({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.itemsCount,
    required this.updatedAt,
    required this.previewCovers,
    required this.isSmart,
    required this.smartQueryJson,
  });

  factory CustomListSummary.fromJson(Map<String, dynamic> json) =>
      CustomListSummary(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
        icon: json['icon'] as String?,
        color: json['color'] as String?,
        itemsCount: (json['itemsCount'] as num).toInt(),
        updatedAt: json['updatedAt'] as String,
        previewCovers: (json['previewCovers'] as List<Object?>? ?? const [])
            .cast<String?>()
            .toList(),
        isSmart: json['isSmart'] as bool,
        smartQueryJson: json['smartQueryJson'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is CustomListSummary &&
      other.id == id &&
      other.name == name &&
      other.itemsCount == itemsCount &&
      other.updatedAt == updatedAt &&
      other.isSmart == isSmart;

  @override
  int get hashCode => Object.hash(id, name, itemsCount, updatedAt, isSmart);
}

/// List details omit summary-only fields such as the item count and preview
/// covers.
class CustomListDetail {
  final String id;
  final String name;
  final String? description;
  final String? icon;
  final String? color;
  final String createdAt;
  final List<MediaItem> items;
  final bool isSmart;
  final String? smartQueryJson;

  const CustomListDetail({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.createdAt,
    required this.items,
    required this.isSmart,
    required this.smartQueryJson,
  });

  factory CustomListDetail.fromJson(Map<String, dynamic> json) =>
      CustomListDetail(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
        icon: json['icon'] as String?,
        color: json['color'] as String?,
        createdAt: json['createdAt'] as String,
        items: MediaItem.listFromJson(json['items']),
        isSmart: json['isSmart'] as bool,
        smartQueryJson: json['smartQueryJson'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is CustomListDetail &&
      other.id == id &&
      other.name == name &&
      other.items == items &&
      other.isSmart == isSmart;

  @override
  int get hashCode => Object.hash(id, name, items, isSmart);
}

/// Payload for creating a list.
class CreateListPayload {
  final String name;
  final String? description;
  final String? icon;
  final String? color;
  final String? smartQueryJson;

  const CreateListPayload({
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.smartQueryJson,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'description': description,
    'icon': icon,
    'color': color,
    'smartQueryJson': smartQueryJson,
  };

  @override
  bool operator ==(Object other) =>
      other is CreateListPayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// `type UpdateListPayload = CreateListPayload`.
typedef UpdateListPayload = CreateListPayload;

/// JSON filter for a smart list.
class SmartListQuery {
  static const _unchanged = Object();
  static const _equality = DeepCollectionEquality();

  final List<String>? categories;
  final List<int>? statuses;
  final int? minScore;
  final int? maxScore;
  final bool? onlyUnrated;
  final double? minExternalRating;
  final List<String>? genres;
  final int? releaseYearFrom;
  final int? releaseYearTo;
  final int? maxDurationMinutes;
  final int? maxEpisodes;
  final int? maxPages;
  final int? maxChapters;
  final String? creatorContains;

  /// Release status of the work itself: "FINISHED" | "RELEASING" | "NOT_YET_RELEASED".
  final String? releaseStatus;
  final String? sortBy;
  final String? sortOrder;
  final int? limit;

  const SmartListQuery({
    this.categories,
    this.statuses,
    this.minScore,
    this.maxScore,
    this.onlyUnrated,
    this.minExternalRating,
    this.genres,
    this.releaseYearFrom,
    this.releaseYearTo,
    this.maxDurationMinutes,
    this.maxEpisodes,
    this.maxPages,
    this.maxChapters,
    this.creatorContains,
    this.releaseStatus,
    this.sortBy,
    this.sortOrder,
    this.limit,
  });

  factory SmartListQuery.fromJson(Map<String, dynamic> json) => SmartListQuery(
    categories: (json['categories'] as List<dynamic>?)?.cast<String>().toList(),
    statuses: (json['statuses'] as List<dynamic>?)
        ?.map((e) => (e as num).toInt())
        .toList(),
    minScore: (json['minScore'] as num?)?.toInt(),
    maxScore: (json['maxScore'] as num?)?.toInt(),
    onlyUnrated: json['onlyUnrated'] as bool?,
    minExternalRating: (json['minExternalRating'] as num?)?.toDouble(),
    genres: (json['genres'] as List<dynamic>?)?.cast<String>().toList(),
    releaseYearFrom: (json['releaseYearFrom'] as num?)?.toInt(),
    releaseYearTo: (json['releaseYearTo'] as num?)?.toInt(),
    maxDurationMinutes: (json['maxDurationMinutes'] as num?)?.toInt(),
    maxEpisodes: (json['maxEpisodes'] as num?)?.toInt(),
    maxPages: (json['maxPages'] as num?)?.toInt(),
    maxChapters: (json['maxChapters'] as num?)?.toInt(),
    creatorContains: json['creatorContains'] as String?,
    releaseStatus: json['releaseStatus'] as String?,
    sortBy: json['sortBy'] as String?,
    sortOrder: json['sortOrder'] as String?,
    limit: (json['limit'] as num?)?.toInt(),
  );

  SmartListQuery copyWith({
    Object? categories = _unchanged,
    Object? statuses = _unchanged,
    Object? minScore = _unchanged,
    Object? maxScore = _unchanged,
    Object? onlyUnrated = _unchanged,
    Object? minExternalRating = _unchanged,
    Object? genres = _unchanged,
    Object? releaseYearFrom = _unchanged,
    Object? releaseYearTo = _unchanged,
    Object? maxDurationMinutes = _unchanged,
    Object? maxEpisodes = _unchanged,
    Object? maxPages = _unchanged,
    Object? maxChapters = _unchanged,
    Object? creatorContains = _unchanged,
    Object? releaseStatus = _unchanged,
    Object? sortBy = _unchanged,
    Object? sortOrder = _unchanged,
    Object? limit = _unchanged,
  }) => SmartListQuery(
    categories: identical(categories, _unchanged)
        ? this.categories
        : categories as List<String>?,
    statuses: identical(statuses, _unchanged)
        ? this.statuses
        : statuses as List<int>?,
    minScore: identical(minScore, _unchanged)
        ? this.minScore
        : minScore as int?,
    maxScore: identical(maxScore, _unchanged)
        ? this.maxScore
        : maxScore as int?,
    onlyUnrated: identical(onlyUnrated, _unchanged)
        ? this.onlyUnrated
        : onlyUnrated as bool?,
    minExternalRating: identical(minExternalRating, _unchanged)
        ? this.minExternalRating
        : (minExternalRating as num?)?.toDouble(),
    genres: identical(genres, _unchanged)
        ? this.genres
        : genres as List<String>?,
    releaseYearFrom: identical(releaseYearFrom, _unchanged)
        ? this.releaseYearFrom
        : releaseYearFrom as int?,
    releaseYearTo: identical(releaseYearTo, _unchanged)
        ? this.releaseYearTo
        : releaseYearTo as int?,
    maxDurationMinutes: identical(maxDurationMinutes, _unchanged)
        ? this.maxDurationMinutes
        : maxDurationMinutes as int?,
    maxEpisodes: identical(maxEpisodes, _unchanged)
        ? this.maxEpisodes
        : maxEpisodes as int?,
    maxPages: identical(maxPages, _unchanged)
        ? this.maxPages
        : maxPages as int?,
    maxChapters: identical(maxChapters, _unchanged)
        ? this.maxChapters
        : maxChapters as int?,
    creatorContains: identical(creatorContains, _unchanged)
        ? this.creatorContains
        : creatorContains as String?,
    releaseStatus: identical(releaseStatus, _unchanged)
        ? this.releaseStatus
        : releaseStatus as String?,
    sortBy: identical(sortBy, _unchanged) ? this.sortBy : sortBy as String?,
    sortOrder: identical(sortOrder, _unchanged)
        ? this.sortOrder
        : sortOrder as String?,
    limit: identical(limit, _unchanged) ? this.limit : limit as int?,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'categories': categories,
    'statuses': statuses,
    'minScore': minScore,
    'maxScore': maxScore,
    'onlyUnrated': onlyUnrated,
    'minExternalRating': minExternalRating,
    'genres': genres,
    'releaseYearFrom': releaseYearFrom,
    'releaseYearTo': releaseYearTo,
    'maxDurationMinutes': maxDurationMinutes,
    'maxEpisodes': maxEpisodes,
    'maxPages': maxPages,
    'maxChapters': maxChapters,
    'creatorContains': creatorContains,
    'releaseStatus': releaseStatus,
    'sortBy': sortBy,
    'sortOrder': sortOrder,
    'limit': limit,
  };

  @override
  bool operator ==(Object other) =>
      other is SmartListQuery && _equality.equals(other.toJson(), toJson());

  @override
  int get hashCode => _equality.hash(toJson());
}

// ---------------------------------------------------------------------------
// Import.
// ---------------------------------------------------------------------------

class ImportResultItemDto {
  final String? mediaItemId;
  final String title;
  final String type;
  final String resultKind;
  final String? coverUrl;
  final String? author;
  final String? sourceListName;
  final int status;
  final String? matchedLibraryItemId;
  final String? matchedLibraryTitle;
  final int? matchPercentage;

  const ImportResultItemDto({
    this.mediaItemId,
    required this.title,
    required this.type,
    required this.resultKind,
    this.coverUrl,
    this.author,
    this.sourceListName,
    this.status = 0,
    this.matchedLibraryItemId,
    this.matchedLibraryTitle,
    this.matchPercentage,
  });

  factory ImportResultItemDto.fromJson(Map<String, dynamic> json) =>
      ImportResultItemDto(
        mediaItemId: json['mediaItemId'] as String?,
        title: (json['title'] as String?) ?? '',
        type: (json['type'] as String?) ?? 'manga',
        resultKind: (json['resultKind'] as String?) ?? 'Imported',
        coverUrl: json['coverUrl'] as String?,
        author: json['author'] as String?,
        sourceListName: json['sourceListName'] as String?,
        status: (json['status'] as num?)?.toInt() ?? 0,
        matchedLibraryItemId: json['matchedLibraryItemId'] as String?,
        matchedLibraryTitle: json['matchedLibraryTitle'] as String?,
        matchPercentage: (json['matchPercentage'] as num?)?.toInt(),
      );
}

class ImportResultDto {
  final int totalFound;
  final int importedCount;
  final int skippedDuplicates;
  final int mergedCount;
  final int clarificationCount;
  final String? targetListId;
  final String? targetListName;
  final List<String>? skippedTitles;
  final List<ImportResultItemDto>? items;
  final String? dumpUrl;
  final String? dumpFileName;

  const ImportResultDto({
    required this.totalFound,
    required this.importedCount,
    required this.skippedDuplicates,
    this.mergedCount = 0,
    this.clarificationCount = 0,
    required this.targetListId,
    required this.targetListName,
    required this.skippedTitles,
    this.items,
    required this.dumpUrl,
    required this.dumpFileName,
  });

  factory ImportResultDto.fromJson(Map<String, dynamic> json) =>
      ImportResultDto(
        totalFound: (json['totalFound'] as num).toInt(),
        importedCount: (json['importedCount'] as num).toInt(),
        skippedDuplicates: (json['skippedDuplicates'] as num).toInt(),
        mergedCount: (json['mergedCount'] as num?)?.toInt() ?? 0,
        clarificationCount: (json['clarificationCount'] as num?)?.toInt() ?? 0,
        targetListId: json['targetListId'] as String?,
        targetListName: json['targetListName'] as String?,
        skippedTitles: (json['skippedTitles'] as List<Object?>?)
            ?.cast<String>()
            .toList(),
        items: (json['items'] as List<Object?>?)
            ?.map(
              (e) => ImportResultItemDto.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
        dumpUrl: json['dumpUrl'] as String?,
        dumpFileName: json['dumpFileName'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is ImportResultDto &&
      other.totalFound == totalFound &&
      other.importedCount == importedCount &&
      other.skippedDuplicates == skippedDuplicates &&
      other.mergedCount == mergedCount &&
      other.clarificationCount == clarificationCount &&
      other.targetListId == targetListId &&
      other.dumpFileName == dumpFileName;

  @override
  int get hashCode => Object.hash(
    totalFound,
    importedCount,
    skippedDuplicates,
    mergedCount,
    clarificationCount,
    targetListId,
    dumpFileName,
  );
}

/// Steam import payload.
class SteamImportPayload {
  final String? steamId;
  final String? profileUrl;
  final String? steamApiKey;
  final bool skipDuplicates;
  final String? targetListId;
  final String? newListName;

  /// Drop games under this many played minutes (random launches, refund-bait).
  final int? minPlaytimeMinutes;

  /// Pull the player's unlocked achievements per game (needs the Steam Web API key).
  final bool? syncAchievements;

  const SteamImportPayload({
    required this.steamId,
    required this.profileUrl,
    required this.steamApiKey,
    required this.skipDuplicates,
    required this.targetListId,
    required this.newListName,
    required this.minPlaytimeMinutes,
    required this.syncAchievements,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'steamId': steamId,
    'profileUrl': profileUrl,
    'steamApiKey': steamApiKey,
    'skipDuplicates': skipDuplicates,
    'targetListId': targetListId,
    'newListName': newListName,
    'minPlaytimeMinutes': minPlaytimeMinutes,
    'syncAchievements': syncAchievements,
  };

  @override
  bool operator ==(Object other) =>
      other is SteamImportPayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// AniList import payload.
class AniListProfilePayload {
  final String username;
  final bool? createList;
  final String? targetListId;
  final String? newListName;
  final bool? skipDuplicates;

  const AniListProfilePayload({
    required this.username,
    required this.createList,
    required this.targetListId,
    required this.newListName,
    required this.skipDuplicates,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'username': username,
    'createList': createList,
    'targetListId': targetListId,
    'newListName': newListName,
    'skipDuplicates': skipDuplicates,
  };

  @override
  bool operator ==(Object other) =>
      other is AniListProfilePayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// MangaLib import payload.
class MangaLibProfilePayload {
  final String profileUrlOrId;
  final List<int>? siteIds;
  final String? bearerToken;

  /// Standard SocialLib folder ids (1..6) to import; omitted means all.
  final List<int>? statusIds;

  /// Include the user's custom folder ids returned by bookmarks/folder/{userId}.
  final bool? includeCustomFolders;
  final bool? skipDuplicates;
  final String? targetListId;
  final String? newListName;

  const MangaLibProfilePayload({
    required this.profileUrlOrId,
    required this.siteIds,
    required this.bearerToken,
    required this.statusIds,
    required this.includeCustomFolders,
    required this.skipDuplicates,
    required this.targetListId,
    required this.newListName,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'profileUrlOrId': profileUrlOrId,
    'siteIds': siteIds,
    'bearerToken': bearerToken,
    'statusIds': statusIds,
    'includeCustomFolders': includeCustomFolders,
    'skipDuplicates': skipDuplicates,
    'targetListId': targetListId,
    'newListName': newListName,
  };

  @override
  bool operator ==(Object other) =>
      other is MangaLibProfilePayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// Preview entry matching the server's ParsedMediaItemDto. The same fields
/// round-trip when committing the selection.
class ParsedMediaItemDto {
  final String title;
  final String type;
  final int status;
  final int? score;
  final int? currentProgress;
  final int? totalCount;
  final String? author;
  final int? releaseYear;
  final String? watchedAt;
  final String? externalId;
  final String? externalSource;
  final String? coverUrl;
  final String? description;
  final String? genres;
  final String? releaseDate;
  final String? endDate;
  final String? releaseStatus;
  final String? romajiTitle;
  final String? originalTitle;
  final double? rating;
  final int? ratingVotes;
  final String? studio;
  final String? director;
  final int? durationMinutes;
  final String? platform;
  final int? currentVolumes;
  final int? totalVolumes;
  final String? folderName;
  final bool? isCustomFolder;
  final String? notes;
  final String previewId;
  final String sourceProvider;
  final String? sourceSiteName;
  final String sourceListName;
  final bool isExistingInLibrary;
  final List<String>? alternativeTitles;
  final String? malId;
  final String? externalUrl;
  final String duplicateStatus;
  final String? matchedLibraryItemId;
  final String? matchedLibraryTitle;
  final String? matchedLibraryOriginalTitle;
  final String? matchedLibraryAuthor;
  final int? matchedLibraryReleaseYear;
  final int? matchedLibraryTotalCount;
  final int? matchedLibraryScore;
  final String? duplicateMatchReason;
  final int? duplicateConfidence;
  final String? resolutionAction;
  final String? startedAt;
  final String? completedAt;
  final String? updatedAt;
  final String? createdAt;
  final int? playtimeMinutes;
  final String? steamLastPlayedAt;

  const ParsedMediaItemDto({
    required this.title,
    required this.type,
    required this.status,
    this.score,
    this.currentProgress,
    this.totalCount,
    this.author,
    this.releaseYear,
    this.watchedAt,
    this.externalId,
    this.externalSource,
    this.coverUrl,
    this.description,
    this.genres,
    this.releaseDate,
    this.endDate,
    this.releaseStatus,
    this.romajiTitle,
    this.originalTitle,
    this.rating,
    this.ratingVotes,
    this.studio,
    this.director,
    this.durationMinutes,
    this.platform,
    this.currentVolumes,
    this.totalVolumes,
    this.folderName,
    this.isCustomFolder,
    this.notes,
    this.previewId = '',
    this.sourceProvider = '',
    this.sourceSiteName,
    this.sourceListName = '',
    this.isExistingInLibrary = false,
    this.alternativeTitles,
    this.malId,
    this.externalUrl,
    this.duplicateStatus = 'NoMatch',
    this.matchedLibraryItemId,
    this.matchedLibraryTitle,
    this.matchedLibraryOriginalTitle,
    this.matchedLibraryAuthor,
    this.matchedLibraryReleaseYear,
    this.matchedLibraryTotalCount,
    this.matchedLibraryScore,
    this.duplicateMatchReason,
    this.duplicateConfidence,
    this.resolutionAction,
    this.startedAt,
    this.completedAt,
    this.updatedAt,
    this.createdAt,
    this.playtimeMinutes,
    this.steamLastPlayedAt,
  });

  ParsedMediaItemDto copyWith({String? resolutionAction, int? status}) =>
      ParsedMediaItemDto(
        title: title,
        type: type,
        status: status ?? this.status,
        score: score,
        currentProgress: currentProgress,
        totalCount: totalCount,
        author: author,
        releaseYear: releaseYear,
        watchedAt: watchedAt,
        externalId: externalId,
        externalSource: externalSource,
        coverUrl: coverUrl,
        description: description,
        genres: genres,
        releaseDate: releaseDate,
        endDate: endDate,
        releaseStatus: releaseStatus,
        romajiTitle: romajiTitle,
        originalTitle: originalTitle,
        rating: rating,
        ratingVotes: ratingVotes,
        studio: studio,
        director: director,
        durationMinutes: durationMinutes,
        platform: platform,
        currentVolumes: currentVolumes,
        totalVolumes: totalVolumes,
        folderName: folderName,
        isCustomFolder: isCustomFolder,
        notes: notes,
        previewId: previewId,
        sourceProvider: sourceProvider,
        sourceSiteName: sourceSiteName,
        sourceListName: sourceListName,
        isExistingInLibrary: isExistingInLibrary,
        alternativeTitles: alternativeTitles,
        malId: malId,
        externalUrl: externalUrl,
        duplicateStatus: duplicateStatus,
        matchedLibraryItemId: matchedLibraryItemId,
        matchedLibraryTitle: matchedLibraryTitle,
        matchedLibraryOriginalTitle: matchedLibraryOriginalTitle,
        matchedLibraryAuthor: matchedLibraryAuthor,
        matchedLibraryReleaseYear: matchedLibraryReleaseYear,
        matchedLibraryTotalCount: matchedLibraryTotalCount,
        matchedLibraryScore: matchedLibraryScore,
        duplicateMatchReason: duplicateMatchReason,
        duplicateConfidence: duplicateConfidence,
        resolutionAction: resolutionAction ?? this.resolutionAction,
        startedAt: startedAt,
        completedAt: completedAt,
        updatedAt: updatedAt,
        createdAt: createdAt,
        playtimeMinutes: playtimeMinutes,
        steamLastPlayedAt: steamLastPlayedAt,
      );

  static int _parseStatus(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) {
      final asInt = int.tryParse(raw.trim());
      if (asInt != null) return asInt;
      switch (raw.trim().toLowerCase()) {
        case 'planned':
          return 0;
        case 'inprogress':
        case 'in_progress':
          return 1;
        case 'completed':
          return 2;
        case 'onhold':
        case 'on_hold':
          return 3;
        case 'dropped':
          return 4;
      }
    }
    return 0;
  }

  factory ParsedMediaItemDto.fromJson(Map<String, dynamic> json) =>
      ParsedMediaItemDto(
        title: (json['title'] as String?) ?? '',
        type: (json['type'] as String?) ?? 'book',
        status: _parseStatus(json['status']),
        score: (json['score'] as num?)?.toInt(),
        currentProgress: (json['currentProgress'] as num?)?.toInt(),
        totalCount: (json['totalCount'] as num?)?.toInt(),
        author: json['author'] as String?,
        releaseYear: (json['releaseYear'] as num?)?.toInt(),
        watchedAt: json['watchedAt'] as String?,
        externalId: json['externalId'] as String?,
        externalSource: json['externalSource'] as String?,
        coverUrl: json['coverUrl'] as String?,
        description: json['description'] as String?,
        genres: json['genres'] as String?,
        releaseDate: json['releaseDate'] as String?,
        endDate: json['endDate'] as String?,
        releaseStatus: json['releaseStatus'] as String?,
        romajiTitle: json['romajiTitle'] as String?,
        originalTitle: json['originalTitle'] as String?,
        rating: (json['rating'] as num?)?.toDouble(),
        ratingVotes: (json['ratingVotes'] as num?)?.toInt(),
        studio: json['studio'] as String?,
        director: json['director'] as String?,
        durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
        platform: json['platform'] as String?,
        currentVolumes: (json['currentVolumes'] as num?)?.toInt(),
        totalVolumes: (json['totalVolumes'] as num?)?.toInt(),
        folderName: json['folderName'] as String?,
        isCustomFolder: json['isCustomFolder'] as bool?,
        notes: json['notes'] as String?,
        previewId: (json['previewId'] as String?) ?? '',
        sourceProvider: (json['sourceProvider'] as String?) ?? '',
        sourceSiteName: json['sourceSiteName'] as String?,
        sourceListName: (json['sourceListName'] as String?) ?? '',
        isExistingInLibrary: (json['isExistingInLibrary'] as bool?) ?? false,
        alternativeTitles: (json['alternativeTitles'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList(),
        malId: json['malId'] as String?,
        externalUrl: json['externalUrl'] as String?,
        duplicateStatus:
            (json['duplicateStatus'] as String?) ??
            (((json['isExistingInLibrary'] as bool?) ?? false)
                ? 'ExactMatch'
                : 'NoMatch'),
        matchedLibraryItemId: json['matchedLibraryItemId'] as String?,
        matchedLibraryTitle: json['matchedLibraryTitle'] as String?,
        matchedLibraryOriginalTitle:
            json['matchedLibraryOriginalTitle'] as String?,
        matchedLibraryAuthor: json['matchedLibraryAuthor'] as String?,
        matchedLibraryReleaseYear: (json['matchedLibraryReleaseYear'] as num?)
            ?.toInt(),
        matchedLibraryTotalCount: (json['matchedLibraryTotalCount'] as num?)
            ?.toInt(),
        matchedLibraryScore: (json['matchedLibraryScore'] as num?)?.toInt(),
        duplicateMatchReason: json['duplicateMatchReason'] as String?,
        duplicateConfidence: (json['duplicateConfidence'] as num?)?.toInt(),
        resolutionAction: json['resolutionAction'] as String?,
        startedAt: json['startedAt'] as String?,
        completedAt: json['completedAt'] as String?,
        updatedAt: json['updatedAt'] as String?,
        createdAt: json['createdAt'] as String?,
        playtimeMinutes: (json['playtimeMinutes'] as num?)?.toInt(),
        steamLastPlayedAt: json['steamLastPlayedAt'] as String?,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'title': title,
    'type': type,
    'status': status,
    if (score != null) 'score': score,
    if (currentProgress != null) 'currentProgress': currentProgress,
    if (totalCount != null) 'totalCount': totalCount,
    if (author != null) 'author': author,
    if (releaseYear != null) 'releaseYear': releaseYear,
    if (watchedAt != null) 'watchedAt': watchedAt,
    if (externalId != null) 'externalId': externalId,
    if (externalSource != null) 'externalSource': externalSource,
    if (coverUrl != null) 'coverUrl': coverUrl,
    if (description != null) 'description': description,
    if (genres != null) 'genres': genres,
    if (releaseDate != null) 'releaseDate': releaseDate,
    if (endDate != null) 'endDate': endDate,
    if (releaseStatus != null) 'releaseStatus': releaseStatus,
    if (romajiTitle != null) 'romajiTitle': romajiTitle,
    if (originalTitle != null) 'originalTitle': originalTitle,
    if (rating != null) 'rating': rating,
    if (ratingVotes != null) 'ratingVotes': ratingVotes,
    if (studio != null) 'studio': studio,
    if (director != null) 'director': director,
    if (durationMinutes != null) 'durationMinutes': durationMinutes,
    if (platform != null) 'platform': platform,
    if (currentVolumes != null) 'currentVolumes': currentVolumes,
    if (totalVolumes != null) 'totalVolumes': totalVolumes,
    if (folderName != null) 'folderName': folderName,
    if (isCustomFolder != null) 'isCustomFolder': isCustomFolder,
    if (notes != null) 'notes': notes,
    'previewId': previewId,
    'sourceProvider': sourceProvider,
    if (sourceSiteName != null) 'sourceSiteName': sourceSiteName,
    'sourceListName': sourceListName,
    'isExistingInLibrary': isExistingInLibrary,
    if (alternativeTitles != null) 'alternativeTitles': alternativeTitles,
    if (malId != null) 'malId': malId,
    if (externalUrl != null) 'externalUrl': externalUrl,
    'duplicateStatus': duplicateStatus,
    if (matchedLibraryItemId != null)
      'matchedLibraryItemId': matchedLibraryItemId,
    if (matchedLibraryTitle != null) 'matchedLibraryTitle': matchedLibraryTitle,
    if (matchedLibraryOriginalTitle != null)
      'matchedLibraryOriginalTitle': matchedLibraryOriginalTitle,
    if (matchedLibraryAuthor != null)
      'matchedLibraryAuthor': matchedLibraryAuthor,
    if (matchedLibraryReleaseYear != null)
      'matchedLibraryReleaseYear': matchedLibraryReleaseYear,
    if (matchedLibraryTotalCount != null)
      'matchedLibraryTotalCount': matchedLibraryTotalCount,
    if (matchedLibraryScore != null) 'matchedLibraryScore': matchedLibraryScore,
    if (duplicateMatchReason != null)
      'duplicateMatchReason': duplicateMatchReason,
    if (duplicateConfidence != null) 'duplicateConfidence': duplicateConfidence,
    if (resolutionAction != null) 'resolutionAction': resolutionAction,
    if (startedAt != null) 'startedAt': startedAt,
    if (completedAt != null) 'completedAt': completedAt,
    if (updatedAt != null) 'updatedAt': updatedAt,
    if (createdAt != null) 'createdAt': createdAt,
    if (playtimeMinutes != null) 'playtimeMinutes': playtimeMinutes,
    if (steamLastPlayedAt != null) 'steamLastPlayedAt': steamLastPlayedAt,
  };
}

/// Request for a profile import preview.
class ImportPreviewRequest {
  final bool? saveDump;
  final String provider;
  final String? username;
  final String? profileUrlOrId;
  final List<int>? siteIds;
  final List<int>? statusIds;
  final List<String>? selectedLists;
  final String? bearerToken;
  final bool? includeCustomFolders;
  final String? category;
  final String? steamId;
  final String? profileUrl;
  final String? steamApiKey;
  final int? minPlaytimeMinutes;
  final bool? createCustomLists;
  final int? customFolderStatus;
  final String? customFolderConfigs;
  final String? content;
  final String? fileName;

  const ImportPreviewRequest({
    required this.provider,
    this.saveDump,
    this.username,
    this.profileUrlOrId,
    this.siteIds,
    this.statusIds,
    this.selectedLists,
    this.bearerToken,
    this.includeCustomFolders,
    this.category,
    this.steamId,
    this.profileUrl,
    this.steamApiKey,
    this.minPlaytimeMinutes,
    this.createCustomLists,
    this.customFolderStatus,
    this.customFolderConfigs,
    this.content,
    this.fileName,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'provider': provider,
    if (saveDump != null) 'saveDump': saveDump,
    if (username != null) 'username': username,
    if (profileUrlOrId != null) 'profileUrlOrId': profileUrlOrId,
    if (siteIds != null) 'siteIds': siteIds,
    if (statusIds != null) 'statusIds': statusIds,
    if (selectedLists != null) 'selectedLists': selectedLists,
    if (bearerToken != null) 'bearerToken': bearerToken,
    if (includeCustomFolders != null)
      'includeCustomFolders': includeCustomFolders,
    if (category != null) 'category': category,
    if (steamId != null) 'steamId': steamId,
    if (profileUrl != null) 'profileUrl': profileUrl,
    if (steamApiKey != null) 'steamApiKey': steamApiKey,
    if (minPlaytimeMinutes != null) 'minPlaytimeMinutes': minPlaytimeMinutes,
    if (createCustomLists != null) 'createCustomLists': createCustomLists,
    if (customFolderStatus != null) 'customFolderStatus': customFolderStatus,
    if (customFolderConfigs != null) 'customFolderConfigs': customFolderConfigs,
    if (content != null) 'content': content,
    if (fileName != null) 'fileName': fileName,
  };
}

/// Response to an import preview request.
class ImportPreviewResponseDto {
  final ImportFileReport? fileReport;
  final String provider;
  final List<ParsedMediaItemDto> items;
  final int totalCount;
  final int newCount;
  final int existingCount;
  final int probableDuplicateCount;
  final Map<String, int> countsByList;
  final Map<String, int> countsBySite;
  final String? dumpUrl;
  final String? dumpFileName;
  final String? steamId64;

  const ImportPreviewResponseDto({
    this.fileReport,
    required this.provider,
    required this.items,
    required this.totalCount,
    required this.newCount,
    required this.existingCount,
    this.probableDuplicateCount = 0,
    this.countsByList = const <String, int>{},
    this.countsBySite = const <String, int>{},
    this.dumpUrl,
    this.dumpFileName,
    this.steamId64,
  });

  static Map<String, int> _parseIntMap(Object? raw) {
    if (raw is! Map) return const <String, int>{};
    return <String, int>{
      for (final e in raw.entries)
        if (e.value is num) e.key.toString(): (e.value as num).toInt(),
    };
  }

  factory ImportPreviewResponseDto.fromJson(Map<String, dynamic> json) {
    final itemsList = (json['items'] as List<dynamic>? ?? const [])
        .map((e) => ParsedMediaItemDto.fromJson(e as Map<String, dynamic>))
        .toList();
    final existing =
        (json['existingCount'] as num?)?.toInt() ??
        itemsList.where((i) => i.isExistingInLibrary).length;
    final probable =
        (json['probableDuplicateCount'] as num?)?.toInt() ??
        itemsList.where((i) => i.duplicateStatus == 'ProbableDuplicate').length;
    final total = (json['totalCount'] as num?)?.toInt() ?? itemsList.length;
    final newCount =
        (json['newCount'] as num?)?.toInt() ??
        (total - existing - probable).clamp(0, total);
    return ImportPreviewResponseDto(
      fileReport: ImportFileReport.tryParse(json['fileReport']),
      provider: (json['provider'] as String?) ?? '',
      items: itemsList,
      totalCount: total,
      newCount: newCount,
      existingCount: existing,
      probableDuplicateCount: probable,
      countsByList: _parseIntMap(json['countsByList']),
      countsBySite: _parseIntMap(json['countsBySite']),
      dumpUrl: json['dumpUrl'] as String?,
      dumpFileName: json['dumpFileName'] as String?,
      steamId64: json['steamId64'] as String?,
    );
  }
}

/// Commits the selected import entries.
class ImportCommitRequest {
  final List<ParsedMediaItemDto> items;
  final bool skipDuplicates;
  final String? targetListId;
  final String? newListName;
  final bool createCustomLists;
  final int? customFolderStatus;
  final String? customFolderConfigs;
  final int? totalPreviewCount;
  final List<ParsedMediaItemDto>? skippedItems;
  final String? steamId64;
  final String? steamApiKey;
  final bool syncSteamPlayer;

  const ImportCommitRequest({
    required this.items,
    this.skipDuplicates = true,
    this.targetListId,
    this.newListName,
    this.createCustomLists = false,
    this.customFolderStatus,
    this.customFolderConfigs,
    this.totalPreviewCount,
    this.skippedItems,
    this.steamId64,
    this.steamApiKey,
    this.syncSteamPlayer = true,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'items': items.map((i) => i.toJson()).toList(),
    'skipDuplicates': skipDuplicates,
    if (targetListId != null) 'targetListId': targetListId,
    if (newListName != null) 'newListName': newListName,
    'createCustomLists': createCustomLists,
    if (customFolderStatus != null) 'customFolderStatus': customFolderStatus,
    if (customFolderConfigs != null) 'customFolderConfigs': customFolderConfigs,
    if (totalPreviewCount != null) 'totalPreviewCount': totalPreviewCount,
    if (skippedItems != null && skippedItems!.isNotEmpty)
      'skippedItems': skippedItems!.map((i) => i.toJson()).toList(),
    if (steamId64 != null) 'steamId64': steamId64,
    if (steamApiKey != null) 'steamApiKey': steamApiKey,
    if (!syncSteamPlayer) 'syncSteamPlayer': false,
  };
}

// Media create and update payloads.

/// Fields shared by create payloads. Each subtype supplies its media type.
class CreateMediaBase {
  final String type;
  final String title;
  final MediaStatus status;
  final List<String>? altTitles;
  final int? score;
  final String? coverUrl;
  final String? notes;
  final String? startedAt;
  final String? finishedAt;
  final String? quotesJson;
  final String? description;
  final String? trailerVideoId;
  final String? franchiseId;
  final String? franchiseName;
  final int? franchiseOrder;
  final String? externalId;
  final String? externalSource;
  final String? importSource;
  final double? externalRating;
  final int? externalRatingVotes;
  final String? externalRatingsJson;
  final String? releaseDate;
  final String? endDate;
  final String? releaseStatus;
  final List<String>? genres;
  final List<String>? tags;
  final String? unlockedAchievements;
  final String? userPlatform;

  const CreateMediaBase({
    required this.type,
    required this.title,
    required this.status,
    required this.altTitles,
    required this.score,
    required this.coverUrl,
    required this.notes,
    this.startedAt,
    this.finishedAt,
    this.quotesJson,
    required this.description,
    required this.trailerVideoId,
    required this.franchiseId,
    required this.franchiseName,
    required this.franchiseOrder,
    required this.externalId,
    required this.externalSource,
    required this.importSource,
    required this.externalRating,
    required this.externalRatingVotes,
    required this.externalRatingsJson,
    required this.releaseDate,
    required this.endDate,
    required this.releaseStatus,
    required this.genres,
    required this.tags,
    required this.unlockedAchievements,
    required this.userPlatform,
  });

  /// Subclasses extend the common JSON with type-specific fields.
  Map<String, dynamic> toJson() => baseToJson();

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static String? _cleanStr(String? v) =>
      (v != null && v.trim().isNotEmpty) ? v.trim() : null;

  static String? _cleanGuid(String? v) {
    if (v == null) return null;
    final trimmed = v.trim();
    return _uuidRegex.hasMatch(trimmed) ? trimmed : null;
  }

  static int? _cleanScore(int? score) {
    if (score == null) return null;
    if (score >= 1 && score <= 10) return score;
    return null;
  }

  static int? _cleanNonNegative(int? v) => (v != null && v >= 0) ? v : null;

  Map<String, dynamic> baseToJson() => <String, dynamic>{
    'type': type,
    'title': title,
    'status': status.value,
    'altTitles': altTitles,
    'score': _cleanScore(score),
    'coverUrl': _cleanStr(coverUrl),
    'notes': _cleanStr(notes),
    if (startedAt != null) 'startedAt': startedAt,
    if (finishedAt != null) 'finishedAt': finishedAt,
    if (quotesJson != null) 'quotesJson': quotesJson,
    'description': _cleanStr(description),
    'trailerVideoId': _cleanStr(trailerVideoId),
    'franchiseId': _cleanGuid(franchiseId),
    'franchiseName': _cleanStr(franchiseName),
    'franchiseOrder': franchiseOrder,
    'externalId': _cleanStr(externalId),
    'externalSource': _cleanStr(externalSource),
    'importSource': _cleanStr(importSource),
    'externalRating': externalRating,
    'externalRatingVotes': externalRatingVotes,
    'externalRatingsJson': _cleanStr(externalRatingsJson),
    'releaseDate': normalizeIsoDate(releaseDate),
    'endDate': normalizeIsoDate(endDate),
    'releaseStatus': _cleanStr(releaseStatus),
    'genres': (genres != null && genres!.isNotEmpty)
        ? genres!.join(', ')
        : null,
    'tags': (tags != null && tags!.isNotEmpty) ? tags!.join(', ') : null,
    'unlockedAchievements': _cleanStr(unlockedAchievements),
    'userPlatform': _cleanStr(userPlatform),
  };
}

class CreateGamePayload extends CreateMediaBase {
  final String platform;
  final int? hoursPlayed;

  const CreateGamePayload({
    required this.platform,
    required this.hoursPlayed,
    required super.title,
    required super.status,
    required super.altTitles,
    required super.score,
    required super.coverUrl,
    required super.notes,
    super.startedAt,
    super.finishedAt,
    super.quotesJson,
    required super.description,
    required super.trailerVideoId,
    required super.franchiseId,
    required super.franchiseName,
    required super.franchiseOrder,
    required super.externalId,
    required super.externalSource,
    required super.importSource,
    required super.externalRating,
    required super.externalRatingVotes,
    required super.externalRatingsJson,
    required super.releaseDate,
    required super.endDate,
    required super.releaseStatus,
    required super.genres,
    required super.tags,
    required super.unlockedAchievements,
    required super.userPlatform,
  }) : super(type: 'game');

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'platform': platform.trim().isNotEmpty ? platform.trim() : 'PC',
    'hoursPlayed': CreateMediaBase._cleanNonNegative(hoursPlayed),
  };

  @override
  bool operator ==(Object other) =>
      other is CreateGamePayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

class CreateBookPayload extends CreateMediaBase {
  final String author;
  final String? studio;
  final String? isbn;
  final int? totalPages;
  final String? format;
  final int? currentChapter;
  final int? totalChapters;
  final int? currentVolume;
  final int? totalVolumes;

  const CreateBookPayload({
    required this.author,
    required this.studio,
    required this.isbn,
    required this.totalPages,
    required this.format,
    required this.currentChapter,
    required this.totalChapters,
    required this.currentVolume,
    required this.totalVolumes,
    required super.title,
    required super.status,
    required super.altTitles,
    required super.score,
    required super.coverUrl,
    required super.notes,
    super.startedAt,
    super.finishedAt,
    super.quotesJson,
    required super.description,
    required super.trailerVideoId,
    required super.franchiseId,
    required super.franchiseName,
    required super.franchiseOrder,
    required super.externalId,
    required super.externalSource,
    required super.importSource,
    required super.externalRating,
    required super.externalRatingVotes,
    required super.externalRatingsJson,
    required super.releaseDate,
    required super.endDate,
    required super.releaseStatus,
    required super.genres,
    required super.tags,
    required super.unlockedAchievements,
    required super.userPlatform,
  }) : super(type: 'book');

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'author': author.trim().isNotEmpty ? author.trim() : 'Unknown Author',
    'studio': CreateMediaBase._cleanStr(studio),
    'isbn': CreateMediaBase._cleanStr(isbn),
    'totalPages': CreateMediaBase._cleanNonNegative(totalPages),
    'format': CreateMediaBase._cleanStr(format),
    'currentChapter': CreateMediaBase._cleanNonNegative(currentChapter),
    'totalChapters': CreateMediaBase._cleanNonNegative(totalChapters),
    'currentVolume': CreateMediaBase._cleanNonNegative(currentVolume),
    'totalVolumes': CreateMediaBase._cleanNonNegative(totalVolumes),
  };

  @override
  bool operator ==(Object other) =>
      other is CreateBookPayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// Payload for creating a manga volume.
class CreateVolumePayload {
  final int volumeNumber;
  final String title;
  final String? coverUrl;
  final int? totalPages;
  final int? currentPage;
  final int? totalChapters;
  final int? currentChapter;
  final MediaStatus? status;
  final int? score;
  final String? notes;
  final String? releaseDate;

  const CreateVolumePayload({
    required this.volumeNumber,
    required this.title,
    required this.coverUrl,
    required this.totalPages,
    required this.currentPage,
    required this.totalChapters,
    required this.currentChapter,
    required this.status,
    required this.score,
    required this.notes,
    required this.releaseDate,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'volumeNumber': volumeNumber >= 1 ? volumeNumber : 1,
    'title': (title.trim().isNotEmpty) ? title.trim() : 'Volume 1',
    'coverUrl': CreateMediaBase._cleanStr(coverUrl),
    'totalPages': CreateMediaBase._cleanNonNegative(totalPages),
    'currentPage': CreateMediaBase._cleanNonNegative(currentPage),
    'totalChapters': CreateMediaBase._cleanNonNegative(totalChapters),
    'currentChapter': CreateMediaBase._cleanNonNegative(currentChapter),
    'status': status?.value ?? MediaStatus.planned.value,
    'score': CreateMediaBase._cleanScore(score),
    'notes': CreateMediaBase._cleanStr(notes),
    'releaseDate': normalizeIsoDate(releaseDate),
  };

  @override
  bool operator ==(Object other) =>
      other is CreateVolumePayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// Payload for partially updating a manga volume.
class UpdateVolumePayload {
  final String? title;
  final String? coverUrl;
  final int? totalPages;
  final int? currentPage;
  final int? totalChapters;
  final int? currentChapter;
  final MediaStatus? status;
  final int? score;
  final String? notes;

  const UpdateVolumePayload({
    required this.title,
    required this.coverUrl,
    required this.totalPages,
    required this.currentPage,
    required this.totalChapters,
    required this.currentChapter,
    required this.status,
    required this.score,
    required this.notes,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'title': CreateMediaBase._cleanStr(title),
    'coverUrl': CreateMediaBase._cleanStr(coverUrl),
    'totalPages': CreateMediaBase._cleanNonNegative(totalPages),
    'currentPage': CreateMediaBase._cleanNonNegative(currentPage),
    'totalChapters': CreateMediaBase._cleanNonNegative(totalChapters),
    'currentChapter': CreateMediaBase._cleanNonNegative(currentChapter),
    'status': status?.value,
    'score': CreateMediaBase._cleanScore(score),
    'notes': CreateMediaBase._cleanStr(notes),
  };

  @override
  bool operator ==(Object other) =>
      other is UpdateVolumePayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

class CreateMangaPayload extends CreateMediaBase {
  final String? author;
  final String? romajiTitle;
  final int? totalVolumes;
  final int? totalChapters;
  final int? currentVolume;
  final String? format;
  final List<CreateVolumePayload>? volumes;

  const CreateMangaPayload({
    required this.author,
    required this.romajiTitle,
    required this.totalVolumes,
    required this.totalChapters,
    required this.currentVolume,
    this.format,
    required this.volumes,
    required super.title,
    required super.status,
    required super.altTitles,
    required super.score,
    required super.coverUrl,
    required super.notes,
    super.startedAt,
    super.finishedAt,
    super.quotesJson,
    required super.description,
    required super.trailerVideoId,
    required super.franchiseId,
    required super.franchiseName,
    required super.franchiseOrder,
    required super.externalId,
    required super.externalSource,
    required super.importSource,
    required super.externalRating,
    required super.externalRatingVotes,
    required super.externalRatingsJson,
    required super.releaseDate,
    required super.endDate,
    required super.releaseStatus,
    required super.genres,
    required super.tags,
    required super.unlockedAchievements,
    required super.userPlatform,
  }) : super(type: 'manga');

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'author': CreateMediaBase._cleanStr(author),
    'romajiTitle': CreateMediaBase._cleanStr(romajiTitle),
    'format': CreateMediaBase._cleanStr(format),
    'totalVolumes': CreateMediaBase._cleanNonNegative(totalVolumes),
    'totalChapters': CreateMediaBase._cleanNonNegative(totalChapters),
    'currentVolume': CreateMediaBase._cleanNonNegative(currentVolume),
    'volumes': volumes?.map((v) => v.toJson()).toList(),
  };

  @override
  bool operator ==(Object other) =>
      other is CreateMangaPayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

class CreateMoviePayload extends CreateMediaBase {
  final int? durationMinutes;
  final String? director;
  final bool? isAnime;
  final String? studio;
  final String? romajiTitle;

  const CreateMoviePayload({
    required this.durationMinutes,
    required this.director,
    required this.isAnime,
    required this.studio,
    required this.romajiTitle,
    required super.title,
    required super.status,
    required super.altTitles,
    required super.score,
    required super.coverUrl,
    required super.notes,
    super.startedAt,
    super.finishedAt,
    super.quotesJson,
    required super.description,
    required super.trailerVideoId,
    required super.franchiseId,
    required super.franchiseName,
    required super.franchiseOrder,
    required super.externalId,
    required super.externalSource,
    required super.importSource,
    required super.externalRating,
    required super.externalRatingVotes,
    required super.externalRatingsJson,
    required super.releaseDate,
    required super.endDate,
    required super.releaseStatus,
    required super.genres,
    required super.tags,
    required super.unlockedAchievements,
    required super.userPlatform,
  }) : super(type: 'movie');

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'durationMinutes': CreateMediaBase._cleanNonNegative(durationMinutes),
    'director': CreateMediaBase._cleanStr(director),
    'isAnime': isAnime,
    'studio': CreateMediaBase._cleanStr(studio),
    'romajiTitle': CreateMediaBase._cleanStr(romajiTitle),
  };

  @override
  bool operator ==(Object other) =>
      other is CreateMoviePayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// Payload for creating a season.
class CreateSeasonPayload {
  final int seasonNumber;
  final String title;
  final String? coverUrl;
  final int totalEpisodes;
  final MediaStatus? status;
  final int? score;
  final String? notes;
  final String? airDate;
  final String? episodesData;

  const CreateSeasonPayload({
    required this.seasonNumber,
    required this.title,
    required this.coverUrl,
    required this.totalEpisodes,
    required this.status,
    required this.score,
    required this.notes,
    required this.airDate,
    required this.episodesData,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'seasonNumber': seasonNumber >= 1 ? seasonNumber : 1,
    'title': (title.trim().isNotEmpty) ? title.trim() : 'Season 1',
    'coverUrl': CreateMediaBase._cleanStr(coverUrl),
    'totalEpisodes': CreateMediaBase._cleanNonNegative(totalEpisodes) ?? 0,
    'status': status?.value ?? MediaStatus.planned.value,
    'score': CreateMediaBase._cleanScore(score),
    'notes': CreateMediaBase._cleanStr(notes),
    'airDate': normalizeIsoDate(airDate),
    'episodesData': CreateMediaBase._cleanStr(episodesData),
  };

  @override
  bool operator ==(Object other) =>
      other is CreateSeasonPayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

class CreateTvShowPayload extends CreateMediaBase {
  final bool? isAnime;
  final String? studio;
  final String? romajiTitle;
  final String? network;
  final int? durationMinutes;
  final int? episodeDurationMinutes;
  final List<CreateSeasonPayload>? seasons;

  const CreateTvShowPayload({
    required this.isAnime,
    required this.studio,
    required this.romajiTitle,
    required this.network,
    required this.durationMinutes,
    required this.episodeDurationMinutes,
    required this.seasons,
    required super.title,
    required super.status,
    required super.altTitles,
    required super.score,
    required super.coverUrl,
    required super.notes,
    super.startedAt,
    super.finishedAt,
    super.quotesJson,
    required super.description,
    required super.trailerVideoId,
    required super.franchiseId,
    required super.franchiseName,
    required super.franchiseOrder,
    required super.externalId,
    required super.externalSource,
    required super.importSource,
    required super.externalRating,
    required super.externalRatingVotes,
    required super.externalRatingsJson,
    required super.releaseDate,
    required super.endDate,
    required super.releaseStatus,
    required super.genres,
    required super.tags,
    required super.unlockedAchievements,
    required super.userPlatform,
  }) : super(type: 'tvshow');

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'isAnime': isAnime,
    'studio': CreateMediaBase._cleanStr(studio),
    'romajiTitle': CreateMediaBase._cleanStr(romajiTitle),
    'network': CreateMediaBase._cleanStr(network),
    'durationMinutes': CreateMediaBase._cleanNonNegative(durationMinutes),
    'episodeDurationMinutes': CreateMediaBase._cleanNonNegative(
      episodeDurationMinutes,
    ),
    'seasons': seasons?.map((s) => s.toJson()).toList(),
  };

  @override
  bool operator ==(Object other) =>
      other is CreateTvShowPayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// [CreateMediaBase] represents the five media variants. Each subclass
/// serializes to the corresponding server payload.

/// Payload for partially updating a media entry.
class UpdateMediaPayload {
  final String? title;
  final List<String>? altTitles;
  final int? score;
  final bool? clearScore;
  final String? detailedScoreJson;
  final bool? clearDetailedScore;
  final MediaStatus? status;
  final String? notes;
  final String? quotesJson;
  final String? coverUrl;
  final String? startedAt;
  final String? finishedAt;
  final bool? clearStartedAt;
  final bool? clearFinishedAt;
  final String? lastActivityAt;
  final String? franchiseId;
  final String? franchiseName;
  final int? franchiseOrder;
  final String? author;
  final String? isbn;
  final String? format;
  final String? romajiTitle;
  final int? totalVolumes;
  final bool? clearTotalVolumes;
  final int? currentVolume;
  final int? totalChapters;
  final bool? clearTotalChapters;
  final int? currentChapter;
  final int? totalPages;
  final int? currentPage;
  final String? translatedSynopsis;
  final String? translationLanguage;
  final String? platform;
  final int? hoursPlayed;
  final bool? clearHoursPlayed;
  final int? durationMinutes;
  final String? studio;
  final String? network;
  final bool? isAnime;
  final String? userPlatform;

  /// Explicit null means "not supplied"; these flags are what actually clear the value.
  final bool? clearUserPlatform;
  final bool? clearWatchedOn;
  final bool? clearDropReason;
  final String? dropReason;
  final String? dropNotes;
  final String? watchedOn;
  final int? releaseYear;
  final String? genres;
  final String? tags;
  final String? unlockedAchievements;

  /// Cached Related-tab payload plus the source it came from; written after a successful load.
  final String? relatedMediaJson;
  final String? relatedSource;
  final String? achievementsJson;
  final String? recommendationsJson;

  /// Set once the user edits a field by hand; drives the refresh overwrite prompt.
  final bool? isCustomEdited;

  const UpdateMediaPayload({
    this.title,
    this.altTitles,
    this.score,
    this.clearScore,
    this.detailedScoreJson,
    this.clearDetailedScore,
    this.status,
    this.notes,
    this.quotesJson,
    this.coverUrl,
    this.startedAt,
    this.finishedAt,
    this.clearStartedAt,
    this.clearFinishedAt,
    this.lastActivityAt,
    this.franchiseId,
    this.franchiseName,
    this.franchiseOrder,
    this.author,
    this.isbn,
    this.format,
    this.romajiTitle,
    this.totalVolumes,
    this.clearTotalVolumes,
    this.currentVolume,
    this.totalChapters,
    this.clearTotalChapters,
    this.currentChapter,
    this.totalPages,
    this.currentPage,
    this.translatedSynopsis,
    this.translationLanguage,
    this.platform,
    this.hoursPlayed,
    this.clearHoursPlayed,
    this.durationMinutes,
    this.studio,
    this.network,
    this.isAnime,
    this.userPlatform,
    this.clearUserPlatform,
    this.clearWatchedOn,
    this.clearDropReason,
    this.dropReason,
    this.dropNotes,
    this.watchedOn,
    this.releaseYear,
    this.genres,
    this.tags,
    this.unlockedAchievements,
    this.relatedMediaJson,
    this.relatedSource,
    this.achievementsJson,
    this.recommendationsJson,
    this.isCustomEdited,
  });

  // The server binds clear flags to non-nullable booleans. Sending null
  // rejects the entire edit, including unrelated changes such as a score.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'title': title,
    'altTitles': altTitles,
    'score': score,
    if (clearScore != null) 'clearScore': clearScore,
    'detailedScoreJson': detailedScoreJson,
    if (clearDetailedScore != null) 'clearDetailedScore': clearDetailedScore,
    'status': status?.value,
    'notes': notes,
    'quotesJson': quotesJson,
    'coverUrl': coverUrl,
    'startedAt': startedAt,
    'finishedAt': finishedAt,
    if (clearStartedAt != null) 'clearStartedAt': clearStartedAt,
    if (clearFinishedAt != null) 'clearFinishedAt': clearFinishedAt,
    'lastActivityAt': lastActivityAt,
    'franchiseId': franchiseId,
    'franchiseName': franchiseName,
    'franchiseOrder': franchiseOrder,
    'author': author,
    'isbn': isbn,
    'format': format,
    'romajiTitle': romajiTitle,
    'totalVolumes': totalVolumes,
    if (clearTotalVolumes != null) 'clearTotalVolumes': clearTotalVolumes,
    'currentVolume': currentVolume,
    'totalChapters': totalChapters,
    if (clearTotalChapters != null) 'clearTotalChapters': clearTotalChapters,
    'currentChapter': currentChapter,
    'totalPages': totalPages,
    'currentPage': currentPage,
    'translatedSynopsis': translatedSynopsis,
    'translationLanguage': translationLanguage,
    'platform': platform,
    if (hoursPlayed != null) 'hoursPlayed': hoursPlayed,
    if (clearHoursPlayed != null) 'clearHoursPlayed': clearHoursPlayed,
    if (durationMinutes != null) 'durationMinutes': durationMinutes,
    if (studio != null) 'studio': studio,
    if (network != null) 'network': network,
    if (isAnime != null) 'isAnime': isAnime,
    'userPlatform': userPlatform,
    if (clearUserPlatform != null) 'clearUserPlatform': clearUserPlatform,
    if (clearWatchedOn != null) 'clearWatchedOn': clearWatchedOn,
    if (clearDropReason != null) 'clearDropReason': clearDropReason,
    'dropReason': dropReason,
    'dropNotes': dropNotes,
    'watchedOn': watchedOn,
    'releaseYear': releaseYear,
    'genres': genres,
    'tags': tags,
    'unlockedAchievements': unlockedAchievements,
    'relatedMediaJson': relatedMediaJson,
    'relatedSource': relatedSource,
    'achievementsJson': achievementsJson,
    'recommendationsJson': recommendationsJson,
    'isCustomEdited': isCustomEdited,
  };

  @override
  bool operator ==(Object other) =>
      other is UpdateMediaPayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

// ---------------------------------------------------------------------------
// Sources / search / api tokens (read-only).
// ---------------------------------------------------------------------------

class SourceInfo {
  final String id;
  final String name;
  final String description;
  final List<String> mediaTypes;
  final bool requiresApiKey;

  /// True when the source works without a key but can still use one (Steam).
  final bool optionalApiKey;
  final bool isConfigured;
  final bool hasKey;
  final String? maskedKey;
  final bool isEnabled;

  /// True for site scrapers (no public API) — the settings list splits on this flag.
  final bool isScraper;

  /// Requests for a proxied source use the configured proxy.
  final bool? isProxied;
  final bool hasSession;
  final String? maskedSession;
  final int? userId;

  const SourceInfo({
    required this.id,
    required this.name,
    required this.description,
    required this.mediaTypes,
    required this.requiresApiKey,
    required this.optionalApiKey,
    required this.isConfigured,
    required this.hasKey,
    required this.maskedKey,
    required this.isEnabled,
    required this.isScraper,
    required this.isProxied,
    this.hasSession = false,
    this.maskedSession,
    this.userId,
  });

  factory SourceInfo.fromJson(Map<String, dynamic> json) {
    final rawUserId = (json['userId'] as num?)?.toInt();
    return SourceInfo(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String,
      mediaTypes: (json['mediaTypes'] as List<Object?>? ?? const [])
          .cast<String>()
          .toList(),
      requiresApiKey: json['requiresApiKey'] as bool,
      optionalApiKey: json['optionalApiKey'] as bool,
      isConfigured: json['isConfigured'] as bool,
      hasKey: json['hasKey'] as bool,
      maskedKey: json['maskedKey'] as String?,
      isEnabled: json['isEnabled'] as bool,
      isScraper: json['isScraper'] as bool,
      isProxied: json['isProxied'] as bool?,
      hasSession: json['hasSession'] as bool? ?? false,
      maskedSession: json['maskedSession'] as String?,
      userId: rawUserId != null && rawUserId > 0 ? rawUserId : null,
    );
  }

  SourceInfo copyWith({
    String? id,
    String? name,
    String? description,
    List<String>? mediaTypes,
    bool? requiresApiKey,
    bool? optionalApiKey,
    bool? isConfigured,
    bool? hasKey,
    String? maskedKey,
    bool? isEnabled,
    bool? isScraper,
    bool? isProxied,
    bool? hasSession,
    String? maskedSession,
    int? userId,
  }) => SourceInfo(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    mediaTypes: mediaTypes ?? this.mediaTypes,
    requiresApiKey: requiresApiKey ?? this.requiresApiKey,
    optionalApiKey: optionalApiKey ?? this.optionalApiKey,
    isConfigured: isConfigured ?? this.isConfigured,
    hasKey: hasKey ?? this.hasKey,
    maskedKey: maskedKey ?? this.maskedKey,
    isEnabled: isEnabled ?? this.isEnabled,
    isScraper: isScraper ?? this.isScraper,
    isProxied: isProxied ?? this.isProxied,
    hasSession: hasSession ?? this.hasSession,
    maskedSession: maskedSession ?? this.maskedSession,
    userId: userId ?? this.userId,
  );

  @override
  bool operator ==(Object other) =>
      other is SourceInfo &&
      other.id == id &&
      other.name == name &&
      other.isEnabled == isEnabled &&
      other.isScraper == isScraper;

  @override
  int get hashCode => Object.hash(id, name, isEnabled, isScraper);
}

/// Context the creator card passes into the search modal: the query is a
/// studio/author name, the type is the category it belongs to and byCreator
/// asks the sources for that creator's works.
class SearchModalContext {
  final String query;
  final String? type;
  final String? source;
  final bool? byCreator;

  const SearchModalContext({
    required this.query,
    required this.type,
    required this.source,
    required this.byCreator,
  });

  @override
  bool operator ==(Object other) =>
      other is SearchModalContext &&
      other.query == query &&
      other.type == type &&
      other.source == source &&
      other.byCreator == byCreator;

  @override
  int get hashCode => Object.hash(query, type, source, byCreator);
}

class ConnectionTestResult {
  final bool success;
  final int latencyMs;
  final String message;

  const ConnectionTestResult({
    required this.success,
    required this.latencyMs,
    required this.message,
  });

  factory ConnectionTestResult.fromJson(Map<String, dynamic> json) =>
      ConnectionTestResult(
        success: json['success'] as bool,
        latencyMs: (json['latencyMs'] as num).toInt(),
        message: json['message'] as String,
      );

  @override
  bool operator ==(Object other) =>
      other is ConnectionTestResult &&
      other.success == success &&
      other.latencyMs == latencyMs &&
      other.message == message;

  @override
  int get hashCode => Object.hash(success, latencyMs, message);
}

class ApiTokenSummary {
  final String id;
  final String name;
  final String tokenPrefix;
  final String createdAt;
  final String? lastUsedAt;
  final String? expiresAt;
  final bool canRead;
  final bool canWrite;
  final bool canDelete;
  final String endpointRuleMode;
  final List<String> endpointScopes;

  const ApiTokenSummary({
    required this.id,
    required this.name,
    required this.tokenPrefix,
    required this.createdAt,
    required this.lastUsedAt,
    required this.expiresAt,
    this.canRead = true,
    this.canWrite = true,
    this.canDelete = true,
    this.endpointRuleMode = 'all',
    this.endpointScopes = const [],
  });

  factory ApiTokenSummary.fromJson(Map<String, dynamic> json) =>
      ApiTokenSummary(
        id: json['id'] as String,
        name: json['name'] as String,
        tokenPrefix: json['tokenPrefix'] as String,
        createdAt: json['createdAt'] as String,
        lastUsedAt: json['lastUsedAt'] as String?,
        expiresAt: json['expiresAt'] as String?,
        canRead: json['canRead'] as bool? ?? true,
        canWrite: json['canWrite'] as bool? ?? true,
        canDelete: json['canDelete'] as bool? ?? true,
        endpointRuleMode: json['endpointRuleMode'] as String? ?? 'all',
        endpointScopes:
            (json['endpointScopes'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );

  @override
  bool operator ==(Object other) =>
      other is ApiTokenSummary &&
      other.id == id &&
      other.name == name &&
      other.tokenPrefix == tokenPrefix &&
      other.canRead == canRead &&
      other.canWrite == canWrite &&
      other.canDelete == canDelete &&
      other.endpointRuleMode == endpointRuleMode &&
      _stringListsEqual(other.endpointScopes, endpointScopes);

  static bool _stringListsEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    tokenPrefix,
    canRead,
    canWrite,
    canDelete,
    endpointRuleMode,
    Object.hashAll(endpointScopes),
  );
}

class ApiTokensResponse {
  final String authRequirementMode;
  final List<ApiTokenSummary> tokens;

  const ApiTokensResponse({
    required this.authRequirementMode,
    required this.tokens,
  });

  factory ApiTokensResponse.fromJson(Map<String, dynamic> json) =>
      ApiTokensResponse(
        authRequirementMode:
            json['authRequirementMode'] as String? ?? 'public_ip_only',
        tokens: (json['tokens'] as List<dynamic>? ?? const [])
            .map((e) => ApiTokenSummary.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class CreateApiTokenResponse {
  final String id;
  final String name;
  final String tokenPrefix;
  final String rawToken;
  final bool canRead;
  final bool canWrite;
  final bool canDelete;
  final String endpointRuleMode;
  final List<String> endpointScopes;

  const CreateApiTokenResponse({
    required this.id,
    required this.name,
    required this.tokenPrefix,
    required this.rawToken,
    this.canRead = true,
    this.canWrite = true,
    this.canDelete = true,
    this.endpointRuleMode = 'all',
    this.endpointScopes = const [],
  });

  factory CreateApiTokenResponse.fromJson(Map<String, dynamic> json) =>
      CreateApiTokenResponse(
        id: json['id'] as String,
        name: json['name'] as String,
        tokenPrefix: json['tokenPrefix'] as String,
        rawToken: json['rawToken'] as String,
        canRead: json['canRead'] as bool? ?? true,
        canWrite: json['canWrite'] as bool? ?? true,
        canDelete: json['canDelete'] as bool? ?? true,
        endpointRuleMode: json['endpointRuleMode'] as String? ?? 'all',
        endpointScopes:
            (json['endpointScopes'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );

  @override
  bool operator ==(Object other) =>
      other is CreateApiTokenResponse &&
      other.id == id &&
      other.name == name &&
      other.rawToken == rawToken;

  @override
  int get hashCode => Object.hash(id, name, rawToken);
}

/// `"auto_refresh" | "air_date" | "release"`.
enum CalendarEventKind {
  autoRefresh('auto_refresh'),
  airDate('air_date'),
  release('release');

  final String wire;
  const CalendarEventKind(this.wire);

  static CalendarEventKind? tryFromWire(String wire) {
    for (final s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }

  static CalendarEventKind fromWire(String wire) =>
      tryFromWire(wire) ??
      (throw ArgumentError.value(
        wire,
        'CalendarEventKind',
        'unknown wire value',
      ));
}

class CalendarItemDto {
  final String mediaId;
  final String title;
  final String type;
  final String? coverUrl;
  final int? currentProgress;
  final int? totalCount;
  final CalendarEventKind kind;
  final String? details;
  final int? episodeNumber;
  final int? seasonNumber;
  final bool? isAnime;

  const CalendarItemDto({
    required this.mediaId,
    required this.title,
    required this.type,
    required this.coverUrl,
    required this.currentProgress,
    required this.totalCount,
    required this.kind,
    required this.details,
    required this.episodeNumber,
    required this.seasonNumber,
    required this.isAnime,
  });

  factory CalendarItemDto.fromJson(Map<String, dynamic> json) =>
      CalendarItemDto(
        mediaId: json['mediaId'] as String,
        title: json['title'] as String,
        type: json['type'] as String,
        coverUrl: json['coverUrl'] as String?,
        currentProgress: _int(json['currentProgress']),
        totalCount: _int(json['totalCount']),
        kind: CalendarEventKind.fromWire(json['kind'] as String),
        details: json['details'] as String?,
        episodeNumber: _int(json['episodeNumber']),
        seasonNumber: _int(json['seasonNumber']),
        isAnime: json['isAnime'] as bool?,
      );

  @override
  bool operator ==(Object other) =>
      other is CalendarItemDto &&
      other.mediaId == mediaId &&
      other.title == title &&
      other.kind == kind &&
      other.episodeNumber == episodeNumber;

  @override
  int get hashCode => Object.hash(mediaId, title, kind, episodeNumber);
}

/// `date` — "YYYY-MM-DD".
class CalendarDayDto {
  final String date;
  final List<CalendarItemDto> items;

  const CalendarDayDto({required this.date, required this.items});

  factory CalendarDayDto.fromJson(Map<String, dynamic> json) => CalendarDayDto(
    date: json['date'] as String,
    items: (json['items'] as List<Object?>? ?? const [])
        .cast<Map<String, dynamic>>()
        .where(
          (e) => CalendarEventKind.tryFromWire(e['kind'] as String) != null,
        )
        .map(CalendarItemDto.fromJson)
        .toList(),
  );

  @override
  bool operator ==(Object other) =>
      other is CalendarDayDto && other.date == date && other.items == items;

  @override
  int get hashCode => Object.hash(date, items);
}

class CalendarScheduleDto {
  final String from;
  final String to;
  final List<CalendarDayDto> days;

  const CalendarScheduleDto({
    required this.from,
    required this.to,
    required this.days,
  });

  factory CalendarScheduleDto.fromJson(Map<String, dynamic> json) =>
      CalendarScheduleDto(
        from: json['from'] as String,
        to: json['to'] as String,
        days: (json['days'] as List<Object?>? ?? const [])
            .map((e) => CalendarDayDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  @override
  bool operator ==(Object other) =>
      other is CalendarScheduleDto &&
      other.from == from &&
      other.to == to &&
      other.days == days;

  @override
  int get hashCode => Object.hash(from, to, days);
}

/// A release within the next 30 days the user is behind on;
/// see /calendar/backlog-deadlines.
class BacklogDeadlineDto {
  final String mediaId;
  final String title;
  final String type;
  final String? coverUrl;

  /// "air_date" — behind on an ongoing; "release" — franchise sequel with an unfinished previous part.
  final CalendarEventKind kind;

  /// "YYYY-MM-DD"
  final String deadlineDate;
  final int daysLeft;
  final int? episodeNumber;
  final int? seasonNumber;

  /// Episodes/chapters left to catch up; null for franchise sequels.
  final int? behindCount;

  /// The previous franchise part to finish first; null for ongoing catch-ups.
  final String? blockerTitle;
  final int? blockerProgress;
  final int? blockerTotalCount;

  const BacklogDeadlineDto({
    required this.mediaId,
    required this.title,
    required this.type,
    required this.coverUrl,
    required this.kind,
    required this.deadlineDate,
    required this.daysLeft,
    required this.episodeNumber,
    required this.seasonNumber,
    required this.behindCount,
    required this.blockerTitle,
    required this.blockerProgress,
    required this.blockerTotalCount,
  });

  factory BacklogDeadlineDto.fromJson(Map<String, dynamic> json) =>
      BacklogDeadlineDto(
        mediaId: json['mediaId'] as String,
        title: json['title'] as String,
        type: json['type'] as String,
        coverUrl: json['coverUrl'] as String?,
        kind: CalendarEventKind.fromWire(json['kind'] as String),
        deadlineDate: json['deadlineDate'] as String,
        daysLeft: (json['daysLeft'] as num).toInt(),
        episodeNumber: _int(json['episodeNumber']),
        seasonNumber: _int(json['seasonNumber']),
        behindCount: _int(json['behindCount']),
        blockerTitle: json['blockerTitle'] as String?,
        blockerProgress: _int(json['blockerProgress']),
        blockerTotalCount: _int(json['blockerTotalCount']),
      );

  @override
  bool operator ==(Object other) =>
      other is BacklogDeadlineDto &&
      other.mediaId == mediaId &&
      other.kind == kind &&
      other.deadlineDate == deadlineDate &&
      other.daysLeft == daysLeft;

  @override
  int get hashCode => Object.hash(mediaId, kind, deadlineDate, daysLeft);
}

/// One yearly/thematic goal with its live progress; see GET /api/goals?year=.
class GoalDto {
  final String id;
  final String title;
  final String? description;

  /// Emoji or icon key shown on the card.
  final String icon;
  final int year;
  final int targetCount;
  final int currentCount;
  final bool isCompleted;

  /// "all" | "book" | "movie" | "anime" | "manga" | "game" | "tvshow".
  final String? category;
  final String? smartQueryJson;

  /// Up to 6 most recent completed titles counting toward the goal (cover strip).
  final List<MediaItem> completedItems;

  const GoalDto({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.year,
    required this.targetCount,
    required this.currentCount,
    required this.isCompleted,
    required this.category,
    required this.smartQueryJson,
    required this.completedItems,
  });

  factory GoalDto.fromJson(Map<String, dynamic> json) => GoalDto(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String?,
    icon: json['icon'] as String,
    year: (json['year'] as num).toInt(),
    targetCount: (json['targetCount'] as num).toInt(),
    currentCount: (json['currentCount'] as num).toInt(),
    isCompleted: json['isCompleted'] as bool,
    category: json['category'] as String?,
    smartQueryJson: json['smartQueryJson'] as String?,
    completedItems: MediaItem.listFromJson(json['completedItems']),
  );

  @override
  bool operator ==(Object other) =>
      other is GoalDto &&
      other.id == id &&
      other.title == title &&
      other.currentCount == currentCount &&
      other.isCompleted == isCompleted;

  @override
  int get hashCode => Object.hash(id, title, currentCount, isCompleted);
}

/// Payload for creating a goal.
class CreateGoalPayload {
  final String title;
  final String? description;
  final String? icon;
  final int year;
  final int targetCount;
  final String? category;
  final String? smartQueryJson;

  const CreateGoalPayload({
    required this.title,
    required this.description,
    required this.icon,
    required this.year,
    required this.targetCount,
    required this.category,
    required this.smartQueryJson,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'title': title,
    'description': description,
    'icon': icon,
    'year': year,
    'targetCount': targetCount,
    'category': category,
    'smartQueryJson': smartQueryJson,
  };

  @override
  bool operator ==(Object other) =>
      other is CreateGoalPayload && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

class ApiRateLimitStatus {
  final String provider;
  final int remaining;
  final int limit;
  final int resetSecondsRemaining;
  final String updatedAt;

  const ApiRateLimitStatus({
    required this.provider,
    required this.remaining,
    required this.limit,
    required this.resetSecondsRemaining,
    required this.updatedAt,
  });

  factory ApiRateLimitStatus.fromJson(Map<String, dynamic> json) =>
      ApiRateLimitStatus(
        provider: json['provider'] as String,
        remaining: (json['remaining'] as num).toInt(),
        limit: (json['limit'] as num).toInt(),
        resetSecondsRemaining: (json['resetSecondsRemaining'] as num).toInt(),
        updatedAt: json['updatedAt'] as String,
      );

  @override
  bool operator ==(Object other) =>
      other is ApiRateLimitStatus &&
      other.provider == provider &&
      other.remaining == remaining &&
      other.limit == limit &&
      other.resetSecondsRemaining == resetSecondsRemaining;

  @override
  int get hashCode =>
      Object.hash(provider, remaining, limit, resetSecondsRemaining);
}
