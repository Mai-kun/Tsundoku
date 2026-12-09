///
/// Category form fields are draft values. The caller converts them to an API payload.
library;

import 'package:tsundoku_flutter/shared/types/models.dart';

/// String values from one season form row.
class SeasonDraft {
  final String seasonNumber;
  final String title;
  final String totalEpisodes;

  const SeasonDraft({
    required this.seasonNumber,
    required this.title,
    required this.totalEpisodes,
  });

  SeasonDraft copyWith({
    String? seasonNumber,
    String? title,
    String? totalEpisodes,
  }) =>
      SeasonDraft(
        seasonNumber: seasonNumber ?? this.seasonNumber,
        title: title ?? this.title,
        totalEpisodes: totalEpisodes ?? this.totalEpisodes,
      );

  @override
  bool operator ==(Object other) =>
      other is SeasonDraft &&
      other.seasonNumber == seasonNumber &&
      other.title == title &&
      other.totalEpisodes == totalEpisodes;

  @override
  int get hashCode => Object.hash(seasonNumber, title, totalEpisodes);
}

class CategoryDraft {
  final String platform;
  final String hoursPlayed;
  final String author;
  final String bookFormat;
  final String totalPages;
  final String totalChapters;
  final String bookTotalVolumes;
  final String currentVolume;
  final String durationMinutes;
  final bool isAnime;
  final String studio;
  final String network;
  final List<SeasonDraft> seasons;

  const CategoryDraft({
    required this.platform,
    required this.hoursPlayed,
    required this.author,
    required this.bookFormat,
    required this.totalPages,
    required this.totalChapters,
    required this.bookTotalVolumes,
    required this.currentVolume,
    required this.durationMinutes,
    required this.isAnime,
    required this.studio,
    required this.network,
    required this.seasons,
  });

  /// Return a fresh draft for each caller.
  static CategoryDraft empty() => CategoryDraft(
        platform: '',
        hoursPlayed: '',
        author: '',
        bookFormat: 'book',
        totalPages: '',
        totalChapters: '',
        bookTotalVolumes: '',
        currentVolume: '',
        durationMinutes: '',
        isAnime: false,
        studio: '',
        network: '',
        seasons: <SeasonDraft>[],
      );

  CategoryDraft copyWith({
    String? platform,
    String? hoursPlayed,
    String? author,
    String? bookFormat,
    String? totalPages,
    String? totalChapters,
    String? bookTotalVolumes,
    String? currentVolume,
    String? durationMinutes,
    bool? isAnime,
    String? studio,
    String? network,
    List<SeasonDraft>? seasons,
  }) =>
      CategoryDraft(
        platform: platform ?? this.platform,
        hoursPlayed: hoursPlayed ?? this.hoursPlayed,
        author: author ?? this.author,
        bookFormat: bookFormat ?? this.bookFormat,
        totalPages: totalPages ?? this.totalPages,
        totalChapters: totalChapters ?? this.totalChapters,
        bookTotalVolumes: bookTotalVolumes ?? this.bookTotalVolumes,
        currentVolume: currentVolume ?? this.currentVolume,
        durationMinutes: durationMinutes ?? this.durationMinutes,
        isAnime: isAnime ?? this.isAnime,
        studio: studio ?? this.studio,
        network: network ?? this.network,
        seasons: seasons ?? this.seasons,
      );
}

/// The caller serializes edited quotes to the API's quotesJson field.
typedef QuoteDraft = MediaQuote;

const List<String> kEditMediaTypes = <String>[
  'game',
  'movie',
  'tvshow',
  'book',
  'manga',
];
