library;

import '../../shared/types/index.dart' show ExternalRelation;
import 'detail_types.dart';

RelatedEntry toRelatedEntry(ExternalRelation relation) {
  final media = relation.media;
  final score = media.rating;

  return RelatedEntry(
    id: media.externalId,
    rawRelationType: relation.relationType,
    title: media.title.isNotEmpty ? media.title : 'Title',
    originalTitle: media.originalTitle,
    romajiTitle: media.romajiTitle,
    coverUrl: media.coverUrl,
    type: media.type,
    format: media.format,
    year: media.releaseYear,
    releaseDate: media.releaseDate,
    endDate: media.endDate,
    releaseStatus: media.releaseStatus,
    score: score,
    ratings: (score != null && score > 0 && media.externalSource != null)
        ? [RatingBadge(source: media.externalSource!, score: score)]
        : null,
    description: media.description,
    trailerVideoId: media.trailerVideoId,
    duration: media.runtimeMinutes,
    episodes: media.totalCount,
    chapters: media.chapters,
    volumes: media.volumes,
    studio: media.studio,
    author: media.author,
    externalSource: media.externalSource,
  );
}
